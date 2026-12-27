/**
 * YogaGeek Premium on the web, through Stripe: $4.99/month, with a 30-day free trial once per account that starts
 * without a card (it ends unless one is added in Stripe's billing page by then).
 * The website starts Stripe Checkout and opens Stripe's billing portal through the callable functions here;
 * Stripe reports every change to the webhook, which keeps billing/{uid} current. That document is what the
 * website and the iPhone app read to know whether an account has Premium; only the server writes it.
 * Beta testers get Premium free with a single-use code from beta_codes/{code} instead (made with beta_codes.py).
 */
const Stripe = require("stripe");
const { HttpsError } = require("firebase-functions/v2/https");
const logger = require("firebase-functions/logger");
const { getFirestore, Timestamp, FieldValue } = require("firebase-admin/firestore");

const TRIAL_DAYS = 30;
/** Stripe keeps retrying a failed renewal for a while; Premium stays on meanwhile */
const PREMIUM_STATUSES = new Set(["trialing", "active", "past_due"]);
/** Where Stripe may send people back to, so links to Checkout can't be pointed at other sites */
const RETURN_ORIGINS = new Set(["https://yogatechie.com", "https://www.yogatechie.com", "http://localhost:5173"]);

const billingDoc = (uid) => getFirestore().doc(`billing/${uid}`);

function returnURL(value) {
  let url;
  try {
    url = new URL(value);
  } catch {
    throw new HttpsError("invalid-argument", "Bad return address.");
  }
  if (!RETURN_ORIGINS.has(url.origin)) throw new HttpsError("invalid-argument", "Bad return address.");
  return `${url.origin}${url.pathname}`;
}

/** A path inside the web app to continue to afterwards, like "/sequences" */
const safeNext = (next) => (typeof next === "string" && /^\/(?!\/)[\w\-/.%?=&]*$/.test(next) ? next : null);

/**
 * The Stripe customer for this account, created the first time it's needed, or again if the saved one is gone
 * (deleted in Stripe, or made with test keys before switching to live ones)
 */
async function customerFor(stripe, uid, email) {
  const existing = (await billingDoc(uid).get()).data()?.stripeCustomerId;
  if (existing) {
    const customer = await stripe.customers.retrieve(existing).catch((error) => {
      if (error.code === "resource_missing") return null;
      throw error;
    });
    if (customer && !customer.deleted) return existing;
  }
  const customer = await stripe.customers.create({ ...(email ? { email } : {}), metadata: { firebaseUID: uid } });
  await billingDoc(uid).set({ stripeCustomerId: customer.id }, { merge: true });
  return customer.id;
}

async function createCheckoutSession(stripe, priceId, request) {
  if (!request.auth) throw new HttpsError("unauthenticated", "Sign in to subscribe.");
  const uid = request.auth.uid;
  const base = returnURL(request.data?.returnUrl);
  const next = safeNext(request.data?.next);
  const billing = (await billingDoc(uid).get()).data() ?? {};
  if (billing.premium) throw new HttpsError("failed-precondition", "This account already has Premium.");

  const customer = await customerFor(stripe, uid, request.auth.token.email);
  const nextParam = next ? `&next=${encodeURIComponent(next)}` : "";
  const session = await stripe.checkout.sessions.create({
    mode: "subscription",
    customer,
    client_reference_id: uid,
    line_items: [{ price: priceId, quantity: 1 }],
    // The free month starts without a card; Checkout asks for one only when something is due today
    payment_method_collection: "if_required",
    subscription_data: {
      metadata: { firebaseUID: uid },
      ...(billing.trialUsed ? {} : {
        trial_period_days: TRIAL_DAYS,
        // Still no card when the month ends: the subscription ends instead of billing
        trial_settings: { end_behavior: { missing_payment_method: "cancel" } },
      }),
    },
    success_url: `${base}#/premium?checkout=success${nextParam}`,
    cancel_url: `${base}#/premium?checkout=cancel${nextParam}`,
  });
  return { url: session.url };
}

/** What subscribers can do on Stripe's billing page, set up here so nothing needs configuring in the Stripe Dashboard */
async function portalConfiguration(stripe) {
  const existing = await stripe.billingPortal.configurations.list({ active: true, limit: 1 });
  if (existing.data[0]) return existing.data[0].id;
  const created = await stripe.billingPortal.configurations.create({
    business_profile: {
      headline: "YogaGeek Premium",
      privacy_policy_url: "https://yogatechie.com/privacy.html",
      terms_of_service_url: "https://yogatechie.com/terms.html",
    },
    features: {
      subscription_cancel: { enabled: true, mode: "at_period_end" },
      payment_method_update: { enabled: true },
      invoice_history: { enabled: true },
    },
  });
  return created.id;
}

async function createBillingPortalSession(stripe, request) {
  if (!request.auth) throw new HttpsError("unauthenticated", "Sign in to manage your subscription.");
  const customer = (await billingDoc(request.auth.uid).get()).data()?.stripeCustomerId;
  if (!customer) throw new HttpsError("failed-precondition", "There's no web subscription on this account.");
  const session = await stripe.billingPortal.sessions.create({
    customer,
    configuration: await portalConfiguration(stripe),
    return_url: returnURL(request.data?.returnUrl),
  });
  return { url: session.url };
}

const toTimestamp = (seconds) => (typeof seconds === "number" ? Timestamp.fromMillis(seconds * 1000) : null);

/** Whether the subscription has a card to charge when the free month ends, its own or the customer's default */
async function hasPaymentMethod(stripe, subscription) {
  if (subscription.default_payment_method || subscription.default_source) return true;
  const customer = await stripe.customers.retrieve(subscription.customer);
  return Boolean(!customer.deleted && (customer.invoice_settings?.default_payment_method || customer.default_source));
}

/** Copies a subscription's current state into billing/{uid} */
async function syncSubscription(stripe, subscriptionId) {
  // Read fresh, since Stripe's events can arrive out of order
  const subscription = await stripe.subscriptions.retrieve(subscriptionId);
  let uid = subscription.metadata?.firebaseUID;
  if (!uid) {
    const match = await getFirestore().collection("billing").where("stripeCustomerId", "==", subscription.customer).limit(1).get();
    uid = match.docs[0]?.id;
  }
  if (!uid) {
    logger.warn("Subscription for an unknown account", { subscriptionId, customer: subscription.customer });
    return;
  }

  const ref = billingDoc(uid);
  const current = (await ref.get()).data() ?? {};
  // An older subscription finishing doesn't switch off a newer one
  if (current.subscriptionId && current.subscriptionId !== subscription.id && current.premium && !PREMIUM_STATUSES.has(subscription.status)) return;

  // Newer Stripe API versions keep the billing period on the subscription's items
  const periodEnd = subscription.current_period_end ?? subscription.items?.data?.[0]?.current_period_end;
  await ref.set({
    // A beta tester keeps Premium whatever happens to a subscription they had before
    premium: current.beta === true || PREMIUM_STATUSES.has(subscription.status),
    status: subscription.status,
    source: "stripe",
    stripeCustomerId: subscription.customer,
    subscriptionId: subscription.id,
    currentPeriodEnd: toTimestamp(periodEnd),
    trialEnd: toTimestamp(subscription.trial_end),
    hasPaymentMethod: await hasPaymentMethod(stripe, subscription),
    cancelAtPeriodEnd: Boolean(subscription.cancel_at_period_end || subscription.cancel_at),
    trialUsed: Boolean(current.trialUsed || subscription.trial_start),
    updatedAt: FieldValue.serverTimestamp(),
  }, { merge: true });
  logger.info("Subscription synced", { uid, status: subscription.status });
}

/** A card added in Stripe's billing page changes the customer, not always the subscription, so its newest one is synced */
async function syncCustomer(stripe, customerId) {
  const { data } = await stripe.subscriptions.list({ customer: customerId, status: "all", limit: 1 });
  if (data[0]) await syncSubscription(stripe, data[0].id);
}

/**
 * The checked event's type and the ID of the object it's about. Stripe sends either full events or thin ones that
 * only name the object (the live destination uses thin ones, and a destination's payload style can't be changed)
 */
function readEvent(stripe, webhookSecret, req) {
  const signature = req.headers["stripe-signature"];
  if (JSON.parse(req.rawBody).object === "v2.core.event") {
    const notification = stripe.parseEventNotification(req.rawBody, signature, webhookSecret);
    // Thin events about Stripe's v1 objects are named like "v1.customer.subscription.updated"
    return { type: notification.type.replace(/^v1\./, ""), objectId: notification.related_object?.id };
  }
  const event = stripe.webhooks.constructEvent(req.rawBody, signature, webhookSecret);
  return { type: event.type, objectId: event.data.object.id };
}

async function handleWebhook(stripe, webhookSecret, req, res) {
  let event;
  try {
    event = readEvent(stripe, webhookSecret, req);
  } catch (error) {
    logger.warn("Webhook signature check failed", { error: error.message });
    res.status(400).send("Bad signature");
    return;
  }
  try {
    if (event.type.startsWith("customer.subscription.")) {
      await syncSubscription(stripe, event.objectId);
    } else if (event.type === "checkout.session.completed") {
      // Thin events don't carry the session, so it's read from Stripe
      const session = await stripe.checkout.sessions.retrieve(event.objectId);
      if (session.subscription) await syncSubscription(stripe, session.subscription);
    } else if (event.type === "customer.updated") {
      await syncCustomer(stripe, event.objectId);
    }
    res.json({ received: true });
  } catch (error) {
    // Stripe tries again later
    logger.error("Webhook handling failed", { type: event.type, error: error.message });
    res.status(500).send("Try again");
  }
}

/** For account deletion: ends any web subscription right away and removes the account's details from Stripe */
async function deleteStripeCustomer(stripe, uid) {
  const customer = (await billingDoc(uid).get()).data()?.stripeCustomerId;
  if (!customer) return;
  // Deleting the customer cancels their subscriptions immediately
  await stripe.customers.del(customer).catch((error) => {
    if (error.code !== "resource_missing") throw error;
  });
}

/** Codes are handed out like "BETA-7KQ4-M2XP" and kept without dashes; people may type them in any case */
const betaCodeID = (value) => (typeof value === "string" ? value.toUpperCase().replace(/[^A-Z0-9]/g, "") : "");

/**
 * Turns on free Premium for a beta tester. Each code works for one account; using it again on that account is
 * harmless. A web subscription the tester already has stops renewing, so they're never charged.
 */
async function redeemBetaCode(stripe, request) {
  if (!request.auth) throw new HttpsError("unauthenticated", "Sign in to use a beta code.");
  const uid = request.auth.uid;
  const code = betaCodeID(request.data?.code);
  if (!code) throw new HttpsError("invalid-argument", "Enter your beta code.");

  const db = getFirestore();
  const codeRef = db.doc(`beta_codes/${code}`);
  const renewing = await db.runTransaction(async (transaction) => {
    const [codeSnap, billingSnap] = await Promise.all([transaction.get(codeRef), transaction.get(billingDoc(uid))]);
    const betaCode = codeSnap.data();
    if (!betaCode || betaCode.revoked) throw new HttpsError("not-found", "That code isn't valid. Check it and try again.");
    if (betaCode.redeemedBy && betaCode.redeemedBy !== uid) throw new HttpsError("already-exists", "That code has already been used.");
    const current = billingSnap.data() ?? {};
    // Someone who's already a tester keeps their code, and this one stays free for someone else
    if (current.beta && current.betaCode !== code) return null;

    if (!betaCode.redeemedBy) transaction.update(codeRef, { redeemedBy: uid, redeemedAt: FieldValue.serverTimestamp() });
    transaction.set(billingDoc(uid), {
      premium: true,
      beta: true,
      betaCode: code,
      betaSince: current.betaSince ?? FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    }, { merge: true });
    const subscribed = current.subscriptionId && PREMIUM_STATUSES.has(current.status) && !current.cancelAtPeriodEnd;
    return subscribed ? current.subscriptionId : null;
  });

  if (renewing) {
    // Premium stays on through the beta; the webhook records the change
    await stripe.subscriptions.update(renewing, { cancel_at_period_end: true });
  }
  logger.info("Beta code redeemed", { uid, code, stoppedRenewal: Boolean(renewing) });
  return { beta: true };
}

const stripeClient = (secretKey) => new Stripe(secretKey);

module.exports = { TRIAL_DAYS, stripeClient, createCheckoutSession, createBillingPortalSession, handleWebhook, deleteStripeCustomer, redeemBetaCode };
