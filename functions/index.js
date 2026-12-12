const crypto = require("crypto");
const { onCall, onRequest, HttpsError } = require("firebase-functions/v2/https");
const { defineSecret, defineString } = require("firebase-functions/params");
const logger = require("firebase-functions/logger");
const { initializeApp } = require("firebase-admin/app");
const { getAuth } = require("firebase-admin/auth");
const { getStorage } = require("firebase-admin/storage");
const { TextToSpeechClient } = require("@google-cloud/text-to-speech");
const { deleteUserData } = require("./accountDeletion");
const billing = require("./billing");
const appleMusic = require("./appleMusic");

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

// Limits that keep one call cheap; the app sends phrases in batches of this size
const MAX_PHRASES = 20;
const MAX_LENGTH = 500;

/**
 * Turns practice phrases (pose names, teaching cues) into natural-voice MP3 recordings.
 * Each phrase is recorded once and kept in Storage under a hash of the voice and text,
 * so repeats (and the same phrase from other users) reuse the recording.
 * Returns a playable link per phrase, or null where recording failed.
 */
exports.synthesizeSpeech = onCall(
  { enforceAppCheck: true, maxInstances: 5, memory: "256MiB", timeoutSeconds: 60 },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Sign in to use the practice voice.");
    }

    const phrases = request.data?.texts;
    const valid = Array.isArray(phrases) &&
      phrases.length > 0 &&
      phrases.length <= MAX_PHRASES &&
      phrases.every((text) => typeof text === "string" && text.trim() !== "" && text.length <= MAX_LENGTH);
    if (!valid) {
      throw new HttpsError("invalid-argument", `Send 1 to ${MAX_PHRASES} phrases of up to ${MAX_LENGTH} characters.`);
    }

    const bucket = getStorage().bucket();
    const results = await Promise.allSettled(phrases.map((text) => recordingURL(bucket, text.trim())));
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

async function recordingURL(bucket, text) {
  const key = crypto.createHash("sha256").update(`${VOICE}|${SPEAKING_RATE}|${text}`).digest("hex");
  const file = bucket.file(`speech/${key}.mp3`);

  let token;
  const [exists] = await file.exists();
  if (exists) {
    const [metadata] = await file.getMetadata();
    token = metadata.metadata?.firebaseStorageDownloadTokens?.split(",")[0];
  }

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
