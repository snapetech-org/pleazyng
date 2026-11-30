# Pleazyng gift-by-email rollout

This adds consumer gifting to the Timeways billing service. A buyer can pay
for one US$2.99 lifetime unlock, plus applicable tax, by entering the
recipient's email twice. A verified Stripe payment queues one email. The
recipient opens its claim link, signs into their own optional Pleazyng account
or creates one and claims the gift. They then use that account on any qualified
store build. Store email addresses can differ. Same-store trial, purchase,
restore and the private operator gift flow are independent.

The buyer portal is a standalone website at `https://billing.pleazyng.app/gift`.
The app has no gift checkout button. The paid web gift and its target stores
are independently gated. In-app consumer gifting would require a separate
reviewed, repeatable product and purchase fulfillment adapter through the
store's own rules. Apple allows in-app gifts under §3.1.1 and account-based
access under §3.1.3(b). Google Play provides promo codes and requires Play
Billing for applicable in-app sales. Microsoft gift eligibility varies by
product. Confirm the exact account entitlement and checkout with every
destination before enabling it. Native gift checkout and direct gift links in
stores are separate from this rollout. [Apple](https://developer.apple.com/app-store/review/guidelines/) · [Play](https://support.google.com/googleplay/android-developer/answer/9858738) · [Microsoft](https://www.microsoft.com/en-ca/store/b/giftterms)

## Configure an isolated test instance

1. Follow the [Timeways billing handoff](timeways-billing-handoff.md). Keep
   the dedicated service user, Unix ingress, isolated root and UID-scoped
   firewall. The gift feature adds exact paths on the existing HTTPS host
   and uses HTTPS egress only. Install only the gift changes to the billing
   vhost. Preserve existing services and the private admin socket.
2. Use a protected test deployment with a separate account database, test
   Stripe keys, and a verified Resend domain. The service and email links use
   the canonical hostname. If testing on an isolated host, route that
   hostname to the test instance only on authorized test systems. Point the
   Stripe test webhook at an authenticated or publicly routable staging
   ingress assigned to that test instance and covered by TLS. Keep the test
   form away from real buyers and use only inboxes whose owners approved
   delivery. Test payments exercise delivery and claiming but cannot award
   production access.
3. In the Stripe Dashboard, use an account scoped to this business and
   configure a restricted API key for creating and reading Checkout Sessions
   and reading Charges and PaymentIntent details as needed for expansion.
   Set up a snapshot webhook endpoint for
   `POST /gift/webhook/stripe`. Subscribe to `checkout.session.completed`,
   `checkout.session.async_payment_succeeded`, `charge.refunded` and
   `charge.dispute.created`. Use the signing secret for this exact endpoint.
   Do not enable connected-account events. Confirm Stripe sends buyer
   receipts and that currency, supported territories, taxes and refund
   treatment are configured for the business. The app fixes the pre-tax
   subtotal at 299 US cents and uses Stripe-hosted card checkout.
4. Verify the Resend sender domain and its SPF, DKIM and DMARC setup. Scope
   the send key to that domain. Disable link tracking or rewriting for
   these emails. The claim secret lives in the URL fragment; verify the
   mail client preserves it. Use a different secret for signing claim links
   and webhook signatures. Keep all secret values in root-owned credential
   files loaded through systemd; keep them out of shell history and proxy logs.

## Runtime settings

Set the nonsecret entries in `billing.env` and uncomment the selected pairs
in `server/deploy/timeways-billing/credentials.conf.example`. Start with
checkout disabled. Keep the regular account service enabled.

| Setting | What the local agent supplies |
| --- | --- |
| `LIFETIME_ACCOUNTS_ENABLED` | `true`; the service uses the existing account database. |
| `LIFETIME_WEB_GIFTS_ENABLED` | Enables claim, webhook, and delivery machinery. Default `false`. |
| `LIFETIME_WEB_GIFTS_LIVE` | `false` with test credentials. Set `true` only in production with live credentials. Default `false`. |
| `LIFETIME_WEB_GIFT_CHECKOUT_ENABLED` | Enables the buy page and new checkout sessions. Default `false`. |
| `LIFETIME_WEB_GIFT_STORES` | Space-separated subset of the already enabled account stores, based on eligibility and real verification. The buyer page lists these stores. |
| `LIFETIME_GIFT_STRIPE_KEY_FILE` | Stripe restricted API key, for the selected mode. |
| `LIFETIME_GIFT_STRIPE_WEBHOOK_FILE` | Signature secret for the Stripe endpoint and mode. |
| `LIFETIME_GIFT_RESEND_KEY_FILE` | Resend send-only API key. |
| `LIFETIME_GIFT_LINK_KEY_FILE` | Stable independent 32-byte signing key as hex. Save it in the recovery secret inventory. |
| `LIFETIME_GIFT_FROM_EMAIL` | Verified email sender, such as `gifts@pleazyng.app` if that domain is verified. |
| `LIFETIME_GIFT_STRIPE_TAX` | Enable Stripe automatic tax when configured for this product. Default `false`. |
| `LIFETIME_ACCOUNTS_GIFT_SECRET_FILE` | Existing private operator credential. Required only for manual grants and reissuing a claim email. |

The website creates one durable order before sending the customer to checkout.
Only an authenticated webhook and an authoritative Stripe payment verification
can settle the order. A success redirect cannot send mail or grant access.
Duplicates are handled atomically. The billing worker retries mail and
reconciles older pending sessions with Stripe when delivery was interrupted.
Expired or undelivered sessions clear their pending data. Stripe and Resend
continue to have their own receipt and mail retention policies.

Reverse-proxy only the exact `GET /gift`, `GET /gift/claim`,
`GET /gift/thanks`, `POST /gift/checkout`, `POST /gift/claim` and
`POST /gift/webhook/stripe` routes using the supplied Caddy configuration.
Do not rewrite or parse the signed webhook JSON before forwarding it. Both
operator gift routes must return 404 over public HTTPS. They only work via
the separate private Unix socket with its operator credential. Preserve
exact origin and referrer policy handling on browser form submissions.

## Qualification before opening checkout

- Build from the exact reviewed revision. Run `go test -race ./...` and
  `go vet ./...` under `server/`. Verify the billing and TLS configurations
  from the Timeways handoff. Confirm public and private listeners are scoped
  as documented.
- Visit the buy and claim pages in a real browser. Confirm the permitted
  sites and price, test both email-entry fields and ensure a successful
  same-origin form reaches Stripe Checkout. Try opening the thank-you page
  and the claim URL in an email scanner. Neither should award a license.
- Prove Stripe test checkout, signed event delivery, durable mail retry,
  authenticated claim into an existing or newly created account, repeat
  claim rejection, a duplicate/reordered webhook, a refund, a dispute
  notification and recovery after a worker restart. Use the test fixture
  ledger to inspect simulated claims. Test Stripe orders never grant the
  production entitlement. Test review purchases independently in the
  regular store test lanes.
- Obtain owner approval before making a live charge. Use a live gift to a
  controlled inbox, then prove receipt, claim and same-account sign-in with
  no purchase on each enabled destination. Verify original-buyer refund
  revokes the recipient gift and preserves any other verified ownership.
  Qualify a second recipient with an existing account and purchase. Record
  platforms, regions, signed build IDs and approved store policy path.
- Confirm production startup uses live Stripe configuration, lists only
  qualified destinations and retains the existing service's CPU, memory,
  network, socket and secret precautions. Enable new checkout and publish
  the standalone gift page after qualification. Use a separate store review
  if adding a native gift purchase or an in-app link.

## Support and rollback

Pause sales with `LIFETIME_WEB_GIFT_CHECKOUT_ENABLED=false`. Leave the web
gift feature, destination coverage, live mode, receipt verification and
claim signing configuration active so already-paid orders can be delivered,
claimed and refunded. Back up the account database and claim signing key.
Monitor Stripe event delivery and Resend accepted/bounced status without
logging recipient addresses, claim links, passphrases or webhook bodies.

An operator can reissue a still-unclaimed paid gift after confirming the
original buyer's order and the intended recipient outside the service. Use
the Pleazyng order UUID in Stripe Checkout metadata as `--order`. Run
`gift-seat.py --credential PATH --order ORDER_UUID --reissue-web` locally
with the existing private operator credential. Enter the corrected address
at the hidden prompt. Reissuing invalidates the prior link. Keep the sale
and any refund with the original Stripe purchaser. A partial refund or
dispute-created event revokes the gift entitlement. If a dispute is
reversed, reconcile the order and any replacement grant with the owner
before issuing a new entitlement.

Privacy check before launch. The service accepts the gift recipient email
for delivery only. It clears the address from the active order when claimed,
revoked or discarded. Provider records and protected backups follow their
own retention schedules. Explain Stripe and Resend in the public notice
and share billing details only through the owner's authorized support
channels.

[Stripe Checkout fulfillment](https://docs.stripe.com/checkout/fulfillment)
· [Stripe webhook signatures](https://docs.stripe.com/webhooks/signature)
· [Resend send API](https://resend.com/docs/api-reference/emails/send-email)
