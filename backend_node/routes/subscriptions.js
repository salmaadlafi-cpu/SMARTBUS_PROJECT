const express = require('express');
const Stripe = require('stripe');
const { Subscription } = require('../models');

const router = express.Router();
const stripe = Stripe(process.env.STRIPE_SECRET_KEY || '');
const subscriptionsByUser = new Map();

function hasStripeConfig() {
  return (
    process.env.STRIPE_SECRET_KEY &&
    process.env.STRIPE_PRICE_ID &&
    !process.env.STRIPE_SECRET_KEY.includes('...') &&
    !process.env.STRIPE_PRICE_ID.includes('...')
  );
}

function toStatus(subscription) {
  return {
    active:
      (subscription.status === 'active' || subscription.status === 'trialing') &&
      subscription.cancel_at_period_end !== true &&
      subscription.status !== 'canceled',
    currentPeriodEnd: subscription.current_period_end || 0,
  };
}

async function remember(userId, customerId, subscription) {
  subscriptionsByUser.set(userId, {
    customerId,
    subscriptionId: subscription.id,
    ...toStatus(subscription),
  });
  try {
    await Subscription.upsert({
      userId,
      stripeCustomerId: customerId,
      stripeSubscriptionId: subscription.id,
      ...toStatus(subscription),
    });
  } catch (_) {}
}

router.post('/subscriptions/create', async (req, res, next) => {
  try {
    if (!hasStripeConfig()) {
      return res.status(503).json({
        error: 'stripe_not_configured',
        message:
          'Stripe n’est pas encore configure. Ajoutez STRIPE_SECRET_KEY et STRIPE_PRICE_ID valides dans .env.',
      });
    }
    const { email, userId } = req.body;
    const customer = await stripe.customers.create({
      email,
      metadata: { userId },
    });
    const subscription = await stripe.subscriptions.create({
      customer: customer.id,
      items: [{ price: process.env.STRIPE_PRICE_ID }],
      payment_behavior: 'default_incomplete',
      payment_settings: { save_default_payment_method: 'on_subscription' },
      expand: ['latest_invoice.payment_intent'],
      metadata: { userId },
    });
    await remember(userId, customer.id, subscription);
    const clientSecret = subscription.latest_invoice?.payment_intent?.client_secret;
    res.json({ clientSecret });
  } catch (error) {
    next(error);
  }
});

router.post('/subscriptions/create-checkout', async (req, res, next) => {
  try {
    if (!hasStripeConfig()) {
      return res.status(503).json({
        error: 'stripe_not_configured',
        message:
          'Stripe nâ€™est pas encore configure. Ajoutez STRIPE_SECRET_KEY et STRIPE_PRICE_ID valides dans .env.',
      });
    }
    const { email, userId, successUrl, cancelUrl } = req.body;
    const baseSuccessUrl = successUrl || 'http://127.0.0.1:8088';
    const baseCancelUrl = cancelUrl || 'http://127.0.0.1:8088';
    const customer = await stripe.customers.create({
      email,
      metadata: { userId },
    });
    const session = await stripe.checkout.sessions.create({
      mode: 'subscription',
      customer: customer.id,
      line_items: [{ price: process.env.STRIPE_PRICE_ID, quantity: 1 }],
      success_url: `${baseSuccessUrl}${baseSuccessUrl.includes('?') ? '&' : '?'}checkout=success&session_id={CHECKOUT_SESSION_ID}`,
      cancel_url: `${baseCancelUrl}${baseCancelUrl.includes('?') ? '&' : '?'}checkout=cancel`,
      client_reference_id: userId,
      subscription_data: {
        metadata: { userId },
      },
      metadata: { userId },
    });
    subscriptionsByUser.set(userId, {
      customerId: customer.id,
      subscriptionId: '',
      active: false,
      currentPeriodEnd: 0,
    });
    res.json({ url: session.url });
  } catch (error) {
    next(error);
  }
});

router.post('/subscriptions/checkout-result', async (req, res, next) => {
  try {
    if (!hasStripeConfig()) {
      return res.status(503).json({
        error: 'stripe_not_configured',
        message:
          'Stripe nâ€™est pas encore configure. Ajoutez STRIPE_SECRET_KEY et STRIPE_PRICE_ID valides dans .env.',
      });
    }
    const { sessionId } = req.body;
    if (!sessionId) {
      return res.status(400).json({ error: 'session_id_required' });
    }
    const session = await stripe.checkout.sessions.retrieve(sessionId, {
      expand: ['subscription'],
    });
    const userId = session.client_reference_id || session.metadata?.userId;
    if (!userId || !session.subscription) {
      return res.status(400).json({ error: 'invalid_checkout_session' });
    }
    const subscription =
      typeof session.subscription === 'string'
        ? await stripe.subscriptions.retrieve(session.subscription)
        : session.subscription;
    await remember(userId, session.customer, subscription);
    res.json({ ok: true, ...toStatus(subscription) });
  } catch (error) {
    next(error);
  }
});

router.get('/subscriptions/status/:userId', async (req, res) => {
  try {
    const storedDb = await Subscription.findOne({
      where: { userId: req.params.userId },
    });
    if (storedDb) {
      return res.json({
        active: storedDb.active === true,
        currentPeriodEnd: storedDb.currentPeriodEnd || 0,
      });
    }
  } catch (_) {}
  const stored = subscriptionsByUser.get(req.params.userId);
  res.json({
    active: stored?.active === true,
    currentPeriodEnd: stored?.currentPeriodEnd || 0,
  });
});

router.post('/subscriptions/cancel', async (req, res, next) => {
  try {
    if (!hasStripeConfig()) {
      return res.status(503).json({
        error: 'stripe_not_configured',
        message:
          'Stripe n’est pas encore configure. Ajoutez les vraies cles Stripe dans .env.',
      });
    }
    const { userId } = req.body;
    let stored = subscriptionsByUser.get(userId);
    if (!stored) {
      const storedDb = await Subscription.findOne({ where: { userId } });
      if (storedDb) {
        stored = {
          customerId: storedDb.stripeCustomerId,
          subscriptionId: storedDb.stripeSubscriptionId,
        };
      }
    }
    if (!stored) return res.status(404).json({ error: 'subscription_not_found' });
    if (!stored.subscriptionId) {
      return res.status(404).json({ error: 'stripe_subscription_not_found' });
    }
    const subscription = await stripe.subscriptions.update(stored.subscriptionId, {
      cancel_at_period_end: true,
    });
    await remember(userId, stored.customerId, subscription);
    try {
      await Subscription.update(
        {
          active: false,
          currentPeriodEnd: subscription.current_period_end || 0,
        },
        { where: { userId } }
      );
      subscriptionsByUser.set(userId, {
        customerId: stored.customerId,
        subscriptionId: stored.subscriptionId,
        active: false,
        currentPeriodEnd: subscription.current_period_end || 0,
      });
    } catch (_) {}
    res.json({
      ok: true,
      active: false,
      cancelAtPeriodEnd: true,
      currentPeriodEnd: subscription.current_period_end || 0,
    });
  } catch (error) {
    next(error);
  }
});

router.post('/webhooks/stripe', async (req, res) => {
  const signature = req.headers['stripe-signature'];
  let event;
  try {
    event = stripe.webhooks.constructEvent(
      req.body,
      signature,
      process.env.STRIPE_WEBHOOK_SECRET || ''
    );
  } catch (error) {
    return res.status(400).send(`Webhook Error: ${error.message}`);
  }

  const subscriptionId =
    event.data.object.subscription || event.data.object.id || undefined;
  const entry = [...subscriptionsByUser.entries()].find(
    ([, value]) => value.subscriptionId === subscriptionId
  );

  if (entry) {
    const [userId, stored] = entry;
    if (event.type === 'invoice.paid') {
      subscriptionsByUser.set(userId, { ...stored, active: true });
    }
    if (
      event.type === 'invoice.payment_failed' ||
      event.type === 'customer.subscription.deleted'
    ) {
      subscriptionsByUser.set(userId, { ...stored, active: false });
    }
  }
  try {
    const storedDb = await Subscription.findOne({
      where: { stripeSubscriptionId: subscriptionId },
    });
    if (storedDb) {
      if (event.type === 'invoice.paid') await storedDb.update({ active: true });
      if (
        event.type === 'invoice.payment_failed' ||
        event.type === 'customer.subscription.deleted'
      ) {
        await storedDb.update({ active: false });
      }
    }
  } catch (_) {}

  res.json({ received: true });
});

module.exports = router;
