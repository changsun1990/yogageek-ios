/**
 * Who signs up and who starts Premium, read from Firebase Authentication, users/{uid} and billing/{uid}, for two
 * readers. Google Ads fetches the sign-ups and free months that came from its ad clicks each day (the click ID and
 * when, never who), so it can learn which searches bring people who sign up. YogaGeek gets a daily email about them.
 */
const { getAuth } = require("firebase-admin/auth");
const { getFirestore } = require("firebase-admin/firestore");
const { TRIAL_DAYS } = require("./billing");

const DAY = 86_400_000;
const TIME_ZONE = "America/Los_Angeles";

/** The conversion actions in Google Ads, which a row must name exactly */
const SIGNUP_CONVERSION = "Website sign-up";
const TRIAL_CONVERSION = "Website free trial";
/** Google Ads counts a conversion this long after the click, as long as the website keeps an ad's tags */
const CLICK_WINDOW_DAYS = 30;
/** Each fetch repeats this many days, so a missed day is caught up; Google Ads skips rows it already has */
const FEED_DAYS = 30;
/**
 * A row that is in every file but names no conversion action, so a data connection always has a row to learn the
 * columns from. Each connection's filter keeps only rows naming its own action.
 */
const EXAMPLE_ROW = "example-not-a-click,Example row (not a conversion),2026-01-01 00:00:00+00:00";
/** Google's click IDs are letters, digits, "-" and "_" */
const CLICK_ID = /^[\w-]{10,200}$/;
/**
 * Google's EU user consent policy asks for consent before reporting ad clicks from the EEA, the UK and Switzerland,
 * so sign-ups whose browser was set to a European time zone are never sent
 */
const EUROPEAN_ZONES = /^(Europe\/|Atlantic\/(Reykjavik|Canary|Madeira|Azores|Faroe))/;

const METHODS = { "google.com": "Google", "apple.com": "Apple", "facebook.com": "Facebook", password: "Email" };

const millis = (timestamp) => (typeof timestamp?.toMillis === "function" ? timestamp.toMillis() : null);

/** When the free month began, which Stripe ends exactly TRIAL_DAYS later */
function trialStart(billing) {
  const end = millis(billing?.trialEnd);
  return end ? end - TRIAL_DAYS * DAY : null;
}

/** Every account's name and email, and the details of those made since `since`, oldest first */
async function loadAccounts(since) {
  const users = [];
  let pageToken;
  do {
    const page = await getAuth().listUsers(1000, pageToken);
    users.push(...page.users);
    pageToken = page.pageToken;
  } while (pageToken);

  const recent = users.filter((user) => Date.parse(user.metadata.creationTime) >= since);
  const db = getFirestore();
  const profiles = recent.length
    ? await db.getAll(...recent.map((user) => db.doc(`users/${user.uid}`)), { fieldMask: ["displayName", "signupSource", "signupTimeZone"] })
    : [];

  return {
    people: new Map(users.map((user) => [user.uid, { name: user.displayName || "", email: user.email || "" }])),
    recent: recent
      .map((user, index) => {
        const profile = profiles[index].data() ?? {};
        return {
          uid: user.uid,
          name: user.displayName || profile.displayName || "",
          email: user.email || "",
          method: METHODS[user.providerData[0]?.providerId] ?? "Other",
          createdAt: Date.parse(user.metadata.creationTime),
          source: profile.signupSource ?? null,
          // Only the website saves it
          timeZone: typeof profile.signupTimeZone === "string" ? profile.signupTimeZone : null,
        };
      })
      .sort((a, b) => a.createdAt - b.createdAt),
  };
}

async function loadBilling() {
  const snapshot = await getFirestore().collection("billing").get();
  return new Map(snapshot.docs.map((doc) => [doc.id, doc.data()]));
}

// MARK: - Google Ads

/** The sign-ups and free months to report to Google Ads, from accounts that came from one of its ad clicks */
function conversions(accounts, billing, now) {
  const rows = [];
  for (const account of accounts) {
    const clickId = account.source?.gclid;
    const clickedAt = millis(account.source?.landedAt);
    if (typeof clickId !== "string" || !CLICK_ID.test(clickId) || !clickedAt) continue;
    if (!account.timeZone || EUROPEAN_ZONES.test(account.timeZone)) continue;
    const add = (name, time) => {
      if (time && time >= now - FEED_DAYS * DAY && time >= clickedAt && time - clickedAt <= CLICK_WINDOW_DAYS * DAY) {
        rows.push({ clickId, name, time });
      }
    };
    add(SIGNUP_CONVERSION, account.createdAt);
    add(TRIAL_CONVERSION, trialStart(billing.get(account.uid)));
  }
  return rows;
}

/**
 * The file Google Ads fetches each day for one of its conversion actions, in its template for conversions from
 * clicks. Its data connections read the first line as the column names, so each time carries its own UTC offset
 * rather than a Parameters line, and they can't learn the columns from a file with no rows, so EXAMPLE_ROW comes
 * first.
 */
async function conversionsCSV(conversionName, now = Date.now()) {
  // A free month can start up to a click window after the sign-up it follows
  const since = now - (FEED_DAYS + CLICK_WINDOW_DAYS) * DAY;
  const [{ recent }, billing] = await Promise.all([loadAccounts(since), loadBilling()]);
  const utc = (time) => new Date(time).toISOString().slice(0, 19).replace("T", " ") + "+00:00";
  return [
    "Google Click ID,Conversion Name,Conversion Time",
    EXAMPLE_ROW,
    ...conversions(recent, billing, now)
      .filter((row) => row.name === conversionName)
      .map((row) => `${row.clickId},${row.name},${utc(row.time)}`),
  ].join("\n") + "\n";
}

// MARK: - Daily report

const dateTime = new Intl.DateTimeFormat("en-US", { timeZone: TIME_ZONE, month: "short", day: "numeric", hour: "numeric", minute: "2-digit" });
const day = new Intl.DateTimeFormat("en-US", { timeZone: TIME_ZONE, month: "short", day: "numeric" });
const formatDay = (timestamp) => (millis(timestamp) ? day.format(millis(timestamp)) : "an unknown date");

function cameFrom(source) {
  if (!source?.source) return "No ad or tagged link";
  if (source.source === "google" && source.medium === "cpc") return source.term ? `Google ad, keyword "${source.term}"` : "Google ad";
  return [source.source, source.medium, source.campaign].filter(Boolean).join(" / ");
}

/** "America/New_York" as "New York" */
const place = (timeZone) => timeZone?.split("/").pop().replace(/_/g, " ");

/** What a billing document remembers from one report to the next, to tell what changed */
const premiumState = (billing) => ({
  status: billing.status ?? null,
  premium: billing.premium === true,
  beta: billing.beta === true,
  hasPaymentMethod: billing.hasPaymentMethod === true,
  cancelAtPeriodEnd: billing.cancelAtPeriodEnd === true,
});

/**
 * What happened to each account's Premium since the last report. Without one (the first report), only free months
 * that started since are listed.
 */
function premiumChanges(billing, previous, since) {
  const changes = [];
  for (const [uid, now] of billing) {
    const notes = [];
    if (!previous) {
      if (trialStart(now) >= since) notes.push(`started the free month, which ends ${formatDay(now.trialEnd)}`);
    } else {
      const before = previous[uid] ?? {};
      const after = premiumState(now);
      if (after.beta && !before.beta) notes.push("became a beta tester");
      if (after.status === "trialing" && before.status !== "trialing") notes.push(`started the free month, which ends ${formatDay(now.trialEnd)}`);
      if (after.status === "trialing" && after.hasPaymentMethod && !before.hasPaymentMethod) notes.push(`added a card, first charge ${formatDay(now.trialEnd)}`);
      if (after.status === "active" && before.status !== "active") notes.push(before.status === "trialing" ? "finished the free month and is now paying" : "subscribed and is paying");
      if (after.status === "past_due" && before.status !== "past_due") notes.push("a payment failed; Stripe will try again");
      if (after.premium && after.cancelAtPeriodEnd && !before.cancelAtPeriodEnd) notes.push(`cancelled; Premium ends ${formatDay(now.currentPeriodEnd)}`);
      if (before.premium && !after.premium) notes.push(before.status === "trialing" ? "the free month ended without a card" : "Premium ended");
    }
    if (notes.length) changes.push({ uid, notes });
  }
  return changes;
}

const escapeHTML = (text) => String(text).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]);

/**
 * The daily email, covering everything since the last one (`state`, saved by the caller once it's sent; null before
 * the first), and the state to save for the next
 */
async function dailyReport(state, now = Date.now()) {
  const since = state?.lastSentAt ?? now - DAY;
  const weekAgo = now - 7 * DAY;
  const [{ people, recent }, billing] = await Promise.all([
    loadAccounts(Math.min(since, now - (FEED_DAYS + CLICK_WINDOW_DAYS) * DAY)),
    loadBilling(),
  ]);

  const newAccounts = recent.filter((account) => account.createdAt >= since);
  const week = recent.filter((account) => account.createdAt >= weekAgo);
  const fromAds = week.filter((account) => account.source?.source === "google" && account.source?.medium === "cpc");
  const changes = premiumChanges(billing, state?.billing ?? null, since);
  const sent = conversions(recent, billing, now);
  const premium = [...billing.values()];
  const trialing = premium.filter((b) => b.status === "trialing" && !b.beta);
  const totals = [
    ["Accounts", people.size],
    ["Sign-ups in the last 7 days", `${week.length}, ${fromAds.length} from Google ads`],
    ["On the free month", `${trialing.length}, ${trialing.filter((b) => b.hasPaymentMethod).length} with a card added`],
    ["Paying", premium.filter((b) => (b.status === "active" || b.status === "past_due") && !b.beta).length],
    ["Beta testers", premium.filter((b) => b.beta).length],
  ];
  const keywords = [...fromAds.reduce((counts, account) => {
    const keyword = account.source.term ? `"${account.source.term}"` : "(no keyword)";
    return counts.set(keyword, (counts.get(keyword) ?? 0) + 1);
  }, new Map())].sort((a, b) => b[1] - a[1]);
  const sentSignups = sent.filter((row) => row.name === SIGNUP_CONVERSION).length;
  const sentTrials = sent.length - sentSignups;
  const adsLine = `Ready for Google Ads to fetch: ${sentSignups} sign-up${sentSignups === 1 ? "" : "s"} and ${sentTrials} free month${sentTrials === 1 ? "" : "s"} from the last ${FEED_DAYS} days`;

  const person = (uid) => people.get(uid) ?? { name: "", email: "Deleted account" };
  const who = ({ name, email }) => (name && email ? `${name} <${email}>` : name || email || "No name or email");
  // Only the website saves the ad or the time zone; without either, the account may be from either
  const details = (account) => [
    `${account.method} sign-in`,
    ...(account.timeZone || account.source ? ["Website"] : []),
    ...(account.timeZone ? [place(account.timeZone)] : []),
    dateTime.format(account.createdAt),
  ].join(" · ");

  const subjectParts = [newAccounts.length ? `${newAccounts.length} new account${newAccounts.length === 1 ? "" : "s"}` : "no new accounts"];
  const trialsStarted = changes.filter((change) => change.notes.some((note) => note.startsWith("started the free month"))).length;
  if (trialsStarted) subjectParts.push(`${trialsStarted} free month${trialsStarted === 1 ? "" : "s"} started`);
  const subject = `YogaGeek: ${subjectParts.join(", ")} · ${day.format(now)}`;
  const heading = `Since ${dateTime.format(since)}`;

  const text = [
    heading,
    "",
    `NEW ACCOUNTS (${newAccounts.length})`,
    ...(newAccounts.length ? newAccounts.flatMap((account) => [`- ${who(account)}`, `  ${details(account)}`, `  Came from: ${cameFrom(account.source)}`]) : ["None"]),
    "",
    `PREMIUM (${changes.length})`,
    ...(changes.length ? changes.map((change) => `- ${who(person(change.uid))}: ${change.notes.join("; ")}`) : ["No changes"]),
    "",
    "TOTALS",
    ...totals.map(([label, value]) => `${label}: ${value}`),
    "",
    "GOOGLE ADS",
    ...(keywords.length ? ["Sign-ups from ads in the last 7 days, by keyword:", ...keywords.map(([keyword, count]) => `  ${keyword}: ${count}`)] : ["No sign-ups from ads in the last 7 days"]),
    adsLine,
  ].join("\n");

  const style = {
    h2: "margin:28px 0 10px;font-size:13px;letter-spacing:.06em;text-transform:uppercase;color:#7a8c83",
    card: "background:#ffffff;border:1px solid rgba(44,62,53,.1);border-radius:12px;padding:14px 16px;margin:0 0 10px",
    muted: "color:#7a8c83;font-size:14px",
  };
  const section = (title, body) => `<h2 style="${style.h2}">${escapeHTML(title)}</h2>${body}`;
  const table = (rows) => `<div style="${style.card}"><table style="width:100%;border-collapse:collapse;font-size:15px">${rows.map(([label, value]) => `<tr><td style="padding:4px 0">${escapeHTML(label)}</td><td style="padding:4px 0;text-align:right;font-weight:600">${escapeHTML(value)}</td></tr>`).join("")}</table></div>`;
  const empty = (message) => `<p style="${style.muted}">${escapeHTML(message)}</p>`;
  const html = `<!doctype html><html><head><meta charset="utf-8"></head><body style="margin:0;background:#faf7f2;color:#2c3e35;font:16px/1.5 -apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,sans-serif">
<div style="max-width:600px;margin:0 auto;padding:24px 16px">
<h1 style="margin:0;font-size:24px">YogaGeek daily report</h1>
<p style="${style.muted};margin:4px 0 0">${escapeHTML(heading)}</p>
${section(`New accounts (${newAccounts.length})`, newAccounts.length ? newAccounts.map((account) => `<div style="${style.card}">
<div style="font-weight:600">${escapeHTML(account.name || "No name")}</div>
<div><a href="mailto:${escapeHTML(account.email)}" style="color:#5a8568">${escapeHTML(account.email)}</a></div>
<div style="${style.muted}">${escapeHTML(details(account))}</div>
<div style="font-size:14px;margin-top:4px">Came from: ${escapeHTML(cameFrom(account.source))}</div>
</div>`).join("") : empty("None"))}
${section(`Premium (${changes.length})`, changes.length ? changes.map((change) => `<div style="${style.card}">
<div style="font-weight:600">${escapeHTML(who(person(change.uid)))}</div>
<div style="font-size:14px">${escapeHTML(change.notes.join("; ").replace(/^./, (c) => c.toUpperCase()))}</div>
</div>`).join("") : empty("No changes"))}
${section("Totals", table(totals))}
${section("Google Ads", `${keywords.length ? `<p style="margin:0 0 6px;font-size:14px">Sign-ups from ads in the last 7 days, by keyword:</p>${table(keywords)}` : empty("No sign-ups from ads in the last 7 days")}<p style="${style.muted}">${escapeHTML(adsLine)}</p>`)}
</div></body></html>`;

  return {
    subject,
    text,
    html,
    state: { lastSentAt: now, billing: Object.fromEntries([...billing].map(([uid, b]) => [uid, premiumState(b)])) },
  };
}

module.exports = { SIGNUP_CONVERSION, TRIAL_CONVERSION, conversionsCSV, dailyReport };
