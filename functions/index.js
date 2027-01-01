const crypto = require("crypto");
const { onCall, onRequest, HttpsError } = require("firebase-functions/v2/https");
const { onSchedule } = require("firebase-functions/v2/scheduler");
const { defineSecret, defineString } = require("firebase-functions/params");
const logger = require("firebase-functions/logger");
const { initializeApp } = require("firebase-admin/app");
const { getAuth } = require("firebase-admin/auth");
const { getFirestore } = require("firebase-admin/firestore");
const { getStorage } = require("firebase-admin/storage");
const { TextToSpeechClient } = require("@google-cloud/text-to-speech");
const nodemailer = require("nodemailer");
const { deleteUserData } = require("./accountDeletion");
const billing = require("./billing");
const appleMusic = require("./appleMusic");
const signups = require("./signups");

initializeApp();
const textToSpeech = new TextToSpeechClient();

// Same voice and pace as the Sanskrit pronunciation clips (pose_audio.py)
const VOICE = "en-US-Chirp3-HD-Achernar";
const SPEAKING_RATE = 0.9;

// Stripe, for YogaGeek Premium on the website. The keys live in Secret Manager; the price is in .env
const STRIPE_SECRET_KEY = defineSecret("STRIPE_SECRET_KEY");
const STRIPE_WEBHOOK_SECRET = defineSecret("STRIPE_WEBHOOK_SECRET");
const STRIPE_PRICE_ID = defineString("STRIPE_PRICE_ID");

// Apple Music during practice on the website. The MusicKit private key lives in Secret Manager; its key ID and
// the Apple Developer team ID are in .env
const APPLE_MUSIC_PRIVATE_KEY = defineSecret("APPLE_MUSIC_PRIVATE_KEY");
const APPLE_MUSIC_KEY_ID = defineString("APPLE_MUSIC_KEY_ID");
const APPLE_TEAM_ID = defineString("APPLE_TEAM_ID");

// The daily email about sign-ups and Premium, sent from YogaGeek's Google Workspace mailbox with an app password.
// The address it goes to is a secret too, so it stays out of this public repository
const REPORT_FROM = "support@yogatechie.com";
const REPORT_SMTP_PASSWORD = defineSecret("REPORT_SMTP_PASSWORD");
const REPORT_TO = defineSecret("REPORT_TO");

// What Google Ads signs in with to fetch the sign-ups from its ad clicks each day, a file for each of its
// conversion actions, since Google Ads connects each action to a file of its own
const ADS_FEED_USER = "googleads";
const ADS_FEED_PASSWORD = defineSecret("ADS_FEED_PASSWORD");
const ADS_FEEDS = { "/website-signups.csv": signups.SIGNUP_CONVERSION, "/website-free-trials.csv": signups.TRIAL_CONVERSION };

// Limits that keep one call cheap; the app sends phrases in batches of this size
const MAX_PHRASES = 20;
const MAX_LENGTH = 500;

// What the voice may record in a day for people who haven't signed in, in characters (about a dollar's worth), so a
// template's demo always has the natural voice but nobody can run up the bill
const VISITOR_CHARACTERS_A_DAY = 40000;

/**
 * Turns practice phrases (pose names, teaching cues) into natural-voice MP3 recordings.
 * Each phrase is recorded once and kept in Storage under a hash of the voice and text,
 * so repeats (and the same phrase from other users) reuse the recording.
 * Returns a playable link per phrase, or null where recording failed.
 * Someone who hasn't signed in, watching a template's demo, gets new recordings too, out of a daily allowance: all of
 * a call's, or none once it's used up.
 */
exports.synthesizeSpeech = onCall(
  { enforceAppCheck: true, maxInstances: 5, memory: "256MiB", timeoutSeconds: 60 },
  async (request) => {
    const phrases = request.data?.texts;
    const valid = Array.isArray(phrases) &&
      phrases.length > 0 &&
      phrases.length <= MAX_PHRASES &&
      phrases.every((text) => typeof text === "string" && text.trim() !== "" && text.length <= MAX_LENGTH);
    if (!valid) {
      throw new HttpsError("invalid-argument", `Send 1 to ${MAX_PHRASES} phrases of up to ${MAX_LENGTH} characters.`);
    }

    const bucket = getStorage().bucket();
    const texts = phrases.map((text) => text.trim());
    let create = true;
    if (!request.auth) {
      const missing = await Promise.all(texts.map(async (text) => ((await recordingFile(bucket, text).exists())[0] ? 0 : text.length)));
      create = await spendVisitorCharacters(missing.reduce((sum, length) => sum + length, 0));
    }
    const results = await Promise.allSettled(texts.map((text) => recordingURL(bucket, text, create)));
    const urls = results.map((result, index) => {
      if (result.status === "fulfilled") return result.value;
      logger.error("Recording failed", { text: phrases[index], error: result.reason?.message });
      return null;
    });
    return { urls };
  },
);

/**
 * Permanently deletes the signed-in user's account: any web subscription, everything they saved, then
 * their sign-in. The data goes first, so a failure leaves an account that can try again, never data
 * without an account.
 */
exports.deleteAccount = onCall(
  { enforceAppCheck: true, maxInstances: 5, memory: "256MiB", timeoutSeconds: 120, secrets: [STRIPE_SECRET_KEY] },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Sign in to delete your account.");
    }

    const uid = request.auth.uid;
    try {
      await billing.deleteStripeCustomer(billing.stripeClient(STRIPE_SECRET_KEY.value()), uid);
      await deleteUserData(uid);
      await getAuth().deleteUser(uid).catch((error) => {
        if (error.code !== "auth/user-not-found") throw error; // gone already from an earlier try
      });
    } catch (error) {
      logger.error("Account deletion failed", { uid, error: error.message });
      throw new HttpsError("internal", "Your account couldn't be fully deleted. Please try again.");
    }
    logger.info("Account deleted", { uid });
    return { deleted: true };
  },
);

/** Starts Stripe Checkout for Premium on the website; returns the Checkout page to send the user to */
exports.createCheckoutSession = onCall(
  { enforceAppCheck: true, maxInstances: 5, memory: "256MiB", secrets: [STRIPE_SECRET_KEY] },
  async (request) => {
    try {
      return await billing.createCheckoutSession(billing.stripeClient(STRIPE_SECRET_KEY.value()), STRIPE_PRICE_ID.value(), request);
    } catch (error) {
      if (error instanceof HttpsError) throw error;
      logger.error("Starting checkout failed", { uid: request.auth?.uid, error: error.message });
      throw new HttpsError("internal", "Checkout couldn't be started. Please try again.");
    }
  },
);

/** Opens Stripe's page for changing the card, seeing invoices or cancelling a web subscription */
exports.createBillingPortalSession = onCall(
  { enforceAppCheck: true, maxInstances: 5, memory: "256MiB", secrets: [STRIPE_SECRET_KEY] },
  async (request) => {
    try {
      return await billing.createBillingPortalSession(billing.stripeClient(STRIPE_SECRET_KEY.value()), request);
    } catch (error) {
      if (error instanceof HttpsError) throw error;
      logger.error("Opening the billing portal failed", { uid: request.auth?.uid, error: error.message });
      throw new HttpsError("internal", "Subscription settings couldn't be opened. Please try again.");
    }
  },
);

/** Turns on free Premium for a beta tester, with a single-use code from beta_codes */
exports.redeemBetaCode = onCall(
  { enforceAppCheck: true, maxInstances: 5, memory: "256MiB", secrets: [STRIPE_SECRET_KEY] },
  async (request) => {
    try {
      return await billing.redeemBetaCode(billing.stripeClient(STRIPE_SECRET_KEY.value()), request);
    } catch (error) {
      if (error instanceof HttpsError) throw error;
      logger.error("Redeeming a beta code failed", { uid: request.auth?.uid, error: error.message });
      throw new HttpsError("internal", "The code couldn't be used right now. Please try again.");
    }
  },
);

/** Stripe calls this for every subscription change; it keeps billing/{uid} current. Signed by Stripe, so no App Check */
/** A developer token that lets the website play Apple Music for someone who connects their account */
exports.appleMusicToken = onCall(
  { enforceAppCheck: true, maxInstances: 5, memory: "256MiB", secrets: [APPLE_MUSIC_PRIVATE_KEY] },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Sign in to connect Apple Music.");
    }
    const { token, expires } = appleMusic.developerToken(APPLE_MUSIC_PRIVATE_KEY.value(), APPLE_MUSIC_KEY_ID.value(), APPLE_TEAM_ID.value());
    return { token, expires };
  },
);

exports.stripeWebhook = onRequest(
  { maxInstances: 5, memory: "256MiB", secrets: [STRIPE_SECRET_KEY, STRIPE_WEBHOOK_SECRET] },
  (req, res) => billing.handleWebhook(billing.stripeClient(STRIPE_SECRET_KEY.value()), STRIPE_WEBHOOK_SECRET.value(), req, res),
);

/**
 * The sign-ups or free months that came from Google ad clicks, as files Google Ads fetches each day on its
 * schedule (Tools > Data manager), signing in with a username and password: .../googleAdsConversions/website-signups.csv
 * and .../googleAdsConversions/website-free-trials.csv
 */
exports.googleAdsConversions = onRequest(
  { maxInstances: 2, memory: "256MiB", secrets: [ADS_FEED_PASSWORD] },
  async (req, res) => {
    const conversionName = ADS_FEEDS[req.path];
    if (!conversionName) {
      res.status(404).send("Not found");
      return;
    }
    if (!signedInAs(req.headers.authorization, ADS_FEED_USER, ADS_FEED_PASSWORD.value())) {
      res.set("WWW-Authenticate", 'Basic realm="YogaGeek"').status(401).send("Sign in");
      return;
    }
    try {
      res.type("text/csv").send(await signups.conversionsCSV(conversionName));
    } catch (error) {
      logger.error("Listing conversions for Google Ads failed", { error: error.message });
      res.status(500).send("Try again");
    }
  },
);

/** Every morning, an email about who signed up and what changed in Premium since the last one */
exports.dailyReport = onSchedule(
  { schedule: "every day 08:00", timeZone: "America/Los_Angeles", memory: "256MiB", timeoutSeconds: 120, secrets: [REPORT_SMTP_PASSWORD, REPORT_TO] },
  async () => {
    const stateRef = getFirestore().doc("admin/dailyReport");
    const report = await signups.dailyReport((await stateRef.get()).data() ?? null);
    const mailer = nodemailer.createTransport({
      host: "smtp.gmail.com",
      port: 465,
      secure: true,
      auth: { user: REPORT_FROM, pass: REPORT_SMTP_PASSWORD.value() },
    });
    await mailer.sendMail({ from: `YogaGeek <${REPORT_FROM}>`, to: REPORT_TO.value(), subject: report.subject, text: report.text, html: report.html });
    // Saved only once it's sent, so the next report covers a day that failed
    await stateRef.set(report.state);
    logger.info("Daily report sent", { subject: report.subject });
  },
);

/** Whether a request's Basic sign-in matches, compared in constant time */
function signedInAs(header, user, password) {
  const match = /^Basic ([A-Za-z0-9+/=]+)$/.exec(header ?? "");
  if (!match) return false;
  const given = Buffer.from(match[1], "base64").toString();
  const digest = (text) => crypto.createHash("sha256").update(text).digest();
  return crypto.timingSafeEqual(digest(given), digest(`${user}:${password}`));
}

/** Where the phrase's recording is kept in Storage, whether it's there yet or not */
function recordingFile(bucket, text) {
  const key = crypto.createHash("sha256").update(`${VOICE}|${SPEAKING_RATE}|${text}`).digest("hex");
  return bucket.file(`speech/${key}.mp3`);
}

/** Takes `characters` from today's allowance for visitors' new recordings; false, taking nothing, once it's used up */
async function spendVisitorCharacters(characters) {
  if (!characters) return true;
  const db = getFirestore();
  const ref = db.doc("admin/visitorSpeech");
  const day = new Date().toISOString().slice(0, 10);
  return db.runTransaction(async (transaction) => {
    const data = (await transaction.get(ref)).data();
    const used = data?.day === day ? data.characters : 0;
    if (used + characters > VISITOR_CHARACTERS_A_DAY) {
      logger.warn("Visitors' recordings are used up for today", { day, used, asked: characters });
      return false;
    }
    transaction.set(ref, { day, characters: used + characters });
    return true;
  });
}

/** The phrase's recording, made now if there isn't one yet and `create` allows it; null if not */
async function recordingURL(bucket, text, create) {
  const file = recordingFile(bucket, text);

  let token;
  const [exists] = await file.exists();
  if (exists) {
    const [metadata] = await file.getMetadata();
    token = metadata.metadata?.firebaseStorageDownloadTokens?.split(",")[0];
  }

  if (!token && !create) return null;
  if (!token) {
    const [response] = await textToSpeech.synthesizeSpeech({
      input: { text },
      voice: { languageCode: "en-US", name: VOICE },
      audioConfig: { audioEncoding: "MP3", speakingRate: SPEAKING_RATE },
    });
    // A download token makes the link playable without signing in, like a link from the Firebase console
    token = crypto.randomUUID();
    await file.save(response.audioContent, {
      contentType: "audio/mpeg",
      metadata: { metadata: { firebaseStorageDownloadTokens: token } },
    });
  }

  return `https://firebasestorage.googleapis.com/v0/b/${bucket.name}/o/${encodeURIComponent(file.name)}?alt=media&token=${token}`;
}
