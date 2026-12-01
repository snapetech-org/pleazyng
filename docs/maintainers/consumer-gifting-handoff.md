# Pleazyng gift-by-email rollout

This adds consumer gifting to the Timeways billing service. A buyer can pay
for one US$2.99 lifetime unlock, plus applicable tax, by entering the
recipient's email twice. A verified Stripe payment queues one email. The
recipient opens its claim link, signs into their own optional Pleazyng account
or creates one and claims the gift. They then use that account on any qualified
store build. Store email addresses can differ. Same-store trial, purchase,
restore and the private operator gift flow are independent.

The standalone checkout remains at `https://billing.pleazyng.app/gift`.
Settings → Lifetime access → **Gift lifetime access** uses the approved
checkout for the buyer's storefront. The buyer signs into a Pleazyng account
and confirms the recipient's email. The recipient claims the email link
into their own account. A verified charge enters the shared delivery and
refund ledger. New sales are disabled by default per storefront.

## Store eligibility and qualification

| Store | Checkout | Before enabling sales |
| --- | --- | --- |
| Apple App Store and Google Play | Native consumable or one-time product | Follow the existing qualification below. |
| Amazon Appstore on Fire OS | Native consumable verified by Amazon RVS | Register `pleazyng_lifetime_gift` at US$2.99 and equivalent local prices. Submit the exact recipient, repeat-purchase and refund flow for Amazon review. |
| Samsung TV | Native Samsung Checkout consumable verified and applied by DPI | Register `pleazyng_lifetime_gift` with type Consumable. Qualify the app-managed `OrderCustomID` and the DPI list/apply credentials with Samsung. |
| LG webOS | Paymentwall Smart TV Checkout in a Pleazyng-owned WPE window | LG recommends Paymentwall. Qualify the WPE runtime and D-pad flow on retail hardware, then submit this exact SKU and payment surface to Seller Lounge and Paymentwall. |
| Microsoft Store on Windows PC | Stripe-hosted checkout opens from the signed-in non-game app | Microsoft permits secure third-party payment in non-game PC apps. Disclose Stripe in Partner Center and obtain review for this build and product classification. This uses the existing Stripe merchant configuration. |
| Roku | Native SceneGraph candidate with gated Roku Pay | Roku requires Roku Pay for transactional apps. Ask whether this repeatable, transferable unlock and cross-store redemption qualify for the documented one-time consumable flow. Keep payment disabled until the exact channel and SKU pass review. |

[Apple](https://developer.apple.com/app-store/review/guidelines/) · [Google Play](https://support.google.com/googleplay/android-developer/answer/9858738) · [Amazon consumables](https://developer.amazon.com/docs/in-app-purchasing/purchase-types.html) · [Samsung Checkout](https://developer.samsung.com/smarttv/develop/guides/samsung-checkout/implementing-the-purchase-process.html) · [LG checkout](https://webostv.developer.lge.com/develop/guides/in-app-purchase) · [Microsoft policy §10.8](https://learn.microsoft.com/windows/apps/publish/store-policies-and-code-of-conduct) · [Roku monetization](https://developer.roku.com/dev/docs/monetization-in-developer-dashboard)

### Amazon Fire OS

- Enable `amazon` in processing/sales only after review. Use the existing
  RVS shared secret. Fire OS uses Amazon IAP. Vega has a separate runtime
  and is outside this Fire OS receipt path.
- Buy with the original Pleazyng buyer account. Amazon's SKU-based purchase
  call carries no Pleazyng order ID. Timeways keeps one open recipient
  reservation per buyer and checks the purchase timestamp against that
  reservation. Verified receipt IDs are globally unique in the ledger.
  Resuming a prior verified receipt retains its original recipient.
- Quit the app immediately after checkout, reopen with the same Amazon and
  Pleazyng accounts and check the pending gift. The app fulfills the
  consumable with Amazon after Timeways records delivery. Test purchase
  cancellation, repeated purchase, duplicate and old receipts, and that a
  refund removes only the corresponding gift. If a charge remains
  unassigned, use the payer's Amazon receipt and the reservation to
  reconcile through support before selling another gift for that buyer.
- Use a separate test database and Amazon Live App Testing where RVS marks
  transactions as test. The Timeways test mode can send a claim email but
  cannot add paid access. App Tester alone does not establish RVS behavior.

### Samsung TV

- Set `LIFETIME_SAMSUNG_GIFT_PRODUCT_ID=pleazyng_lifetime_gift` and reuse the
  existing DPI app ID and security key. The regular lifetime SKU stays
  separate. Enable `samsung` for processing and later for sales.
- Confirm the native sheet displays the actual DPI product and currency.
  The purchase uses the Timeways order as an app-managed `OrderCustomID`.
  Timeways queries that exact signed invoice history and applies the
  consumable after persisting the invoice reference. Test the direct result
  and the worker recovery path after terminating the TV app during checkout.
- Confirm a refunded invoice still reports its cancellation state and
  monitor refund reconciliation. DPI documents an API retention window
  for applied consumables and refund records. Qualify late refund delivery,
  record the merchant-side retention rules, and reconcile through the DPI
  portal if a refund falls beyond that history. Test in a separately
  configured DPI environment. The production adapter rejects non-live mode.

### LG webOS

- Use the existing Smart TV Paymentwall project and authoritative status
  API. Register a distinct one-time gift SKU at exactly USD 2.99 and set
  `LIFETIME_LG_GIFT_PRODUCT_ID`. Use the supplied exact ingress for
  `/gift/lg/<order>` and `/paymentwall/lg/pingback`. Gift orders and the
  existing personal LG purchase retain independent identities.
- Build against a retail-compatible ARM webOS sysroot with WPE WebKit
  2.54+ and the WPE Platform Wayland backend. The app launches its own
  ephemeral checkout window from the installed package, sends the order
  URL over stdin, and returns to the existing sheet when the window
  closes. The gift flow has no system-browser fallback. It is unavailable
  in an IPK without the checkout executable. The billing service requires
  the embedded-presentation request before giving the app a checkout URL.
- Run the existing paid IPK build with
  `PLEAZYNG_REQUIRE_WEBOS_GIFT_CHECKOUT=1`. The CMake and IPK checks fail
  if the executable is missing. With the target SDK, check the packaged
  ARM ELF's shared libraries, WPE web/network subprocess paths, TLS
  trust, and Wayland window focus on the target firmware. ABI-compatible
  WebKit and its runtime dependencies must come from the qualified SDK
  or approved deployment. They are external to this source change.
- On a physical TV, verify the provider UI stays in the Pleazyng-owned
  window, the remote and TV keyboard work inside Paymentwall, and
  Return/Back/close restore focus in Pleazyng. Exercise successful charge,
  cancellation, expired order, missing native runtime, failure to open a
  provider window, lost pingback, and refund before and after claim. Get
  the gift SKU and the exact in-app checkout approved in Seller Lounge.
  The checkout UI cannot award an entitlement. The signed pingback and
  authoritative Paymentwall status bind SKU, amount, risk and order.
  [LG billing SDK](https://webostv.developer.lge.com/develop/guides/in-app-purchase) · [WPE platform](https://wpewebkit.org/about/architecture.html)

### Microsoft Store on Windows

- Enable `microsoft` in the processing/sales lists with Stripe credentials
  and the existing Stripe webhook. `LIFETIME_WEB_GIFT_CHECKOUT_ENABLED` can
  stay off for app-initiated Windows gifts. The ordinary Microsoft Store
  lifetime purchase still uses its existing purchase path.
- Verify Stripe identification, a fresh Pleazyng passphrase for each
  transaction, the browser's checkout confirmation and the signed webhook.
  Test cancelling the Stripe sheet, same-account resumption, offline and
  repeat purchases, cancellation/refund and recipient privacy. Use an MSIX
  non-game Windows PC build. There is no Xbox sales path.
- Review Stripe PCI documentation and disclose this payment path and
  pricing in Partner Center and the store listing. The gift button requires
  an explicit user action after installation.

### Roku

1. Build the free development archive with
   `python3 roku/package.py /tmp/pleazyng-roku.zip`. Sideload it on a Roku
   in Developer Mode. The SceneGraph channel supports HTTPS Jellyfin
   and Emby sign-in, browsing and HLS playback, Plex-server-token sign-in
   and direct MP4 movie playback, and manual HTTPS HLS/MP4 URLs. Plex
   transcoding, PIN sign-in and series browsing still need work.
2. Get written confirmation from
   [Roku Partner Success](https://developer.roku.com/contact) that the
   transferable Pleazyng app unlock qualifies. Ask which one-time
   purchase catalog to use, whether `contentKey` is returned as
   `partnerReferenceId`, whether purchase and refund notifications are
   issued for the exact SKU, and how to distinguish test transactions.
   Confirm whether an existing cross-store Pleazyng entitlement can be
   recognized by the Roku client. Use on-device Roku Pay and on-device
   Pleazyng account entry.
3. Use an isolated staging billing database and hostname with Roku test
   users. Build the staging zip with `--pay-candidate --billing-origin
   https://YOUR-STAGING-HOST`. Set `LIFETIME_WEB_GIFTS_LIVE=false` and
   add `roku` to staging account, gift destination, processing and sales
   lists. Set `LIFETIME_ROKU_CHANNEL_ID`, `LIFETIME_ROKU_GIFT_PRODUCT_ID`
   and the server-only `LIFETIME_ROKU_PAY_KEY_FILE`. Register the exact
   US$2.99 consumable with no coupon and configure JWT/JWS notifications
   to `POST /gift/webhook/roku` on that staging host. The normal
   production archive has the candidate payment code switched off.
4. Inspect the retailer's actual sandbox JSON before enabling sales.
   ChannelStore Catalog 2.0 sends the reserved order as `contentKey`;
   Timeways accepts the verification only when Roku independently
   returns the same ID in `partnerReferenceId`, confirms the channel,
   SKU, USD 2.99 and quantity, and reports an active paid transaction.
   Test or foreign-channel proofs cannot deliver a live gift. If live
   transaction validation omits a mode marker, a verified production
   Roku push must provide the mode proof. No client-supplied order ID
   substitutes for Roku's order binding.
5. Test sign-in, D-pad purchase confirmation, cancellation, process
   termination after purchase, signed push before the client callback,
   duplicate proof, refund before and after claim, cross-account
   rejection and device playback. Confirm `validate-refund` reports the
   original verified purchase ID and that history-restored payments
   retain the same reference. Record the exact hardware, OS, channel
   version and reviewer decision before making the production enable
   change. Production server sales additionally require
   `LIFETIME_ROKU_GIFT_CERTIFIED=true`.
   [ChannelStore one-time purchases](https://developer.roku.com/dev/docs/tvod-app-catalog) · [Transaction validation](https://developer.roku.com/dev/docs/roku-web-service) · [Signed push verification](https://developer.roku.com/dev/docs/push-notifications-jwt)

## Activate Apple App Store and Google Play gifting

1. Register `pleazyng_lifetime_gift` as a separate **consumable** App Store
   product in App Store Connect. Create a **one-time product** with the same
   ID in Play Console. Configure US$2.99 and regional prices there. Disable
   Play multi-quantity, promotional/test offers for the live product, and
   any external redemption flow. Keep the existing lifetime and trial SKUs.
   Give reviewers the buyer, recipient and refund flows. Apple refunds go
   to the original purchaser through Apple. Google Play purchases use
   Google Play Billing. The recipient claims through the email link and
   signs into their Pleazyng account in the app.
2. Configure the existing Apple Server API and Play service-account
   credentials. The Play service account needs product read, consume and
   voided-purchase access for this app. Verify the scopes and permissions
   in Play Console. For Apple, use App Store Server Notifications V2 and
   route gift notifications to
   `https://billing.pleazyng.app/gift/webhook/apple`. If the App Store
   already uses a V2 notification endpoint, forward gift-relevant signed
   payloads through that endpoint and preserve all existing consumers.
   Test both the signed charge notification and refund flow. The app's
   unfinished-transaction recovery works independently of notifications.
   [Apple transaction info](https://developer.apple.com/documentation/appstoreserverapi/get-transaction-info) · [Apple notifications](https://developer.apple.com/documentation/AppStoreServerNotifications/App-Store-Server-Notifications-V2) · [Play purchase lifecycle](https://developer.android.com/google/play/billing/lifecycle/one-time) · [Play voided purchases](https://developers.google.com/android-publisher/api-ref/rest/v3/purchases.voidedpurchases/list)
3. Set `LIFETIME_NATIVE_GIFT_STORES=apple play` to accept existing-store
   payment proofs and reconcile refunds, and set
   `LIFETIME_NATIVE_GIFT_SALES=apple play` to permit new orders when each
   store is qualified. Both lists accept a space-separated subset. Gift sources
   must also be listed in `LIFETIME_ACCOUNTS_STORES` and
   `LIFETIME_WEB_GIFT_STORES`. Store capability
   and gift SKU availability control what the buyer sees. The Stripe
   credentials and checkout switch are optional for native-only operation.
4. Set `LIFETIME_WEB_GIFTS_LIVE=false` in a separately routed staging
   instance with test purchases and a separate database. The same mode
   switch controls Stripe, Apple, Play and Amazon. Gifts from test transactions may
   exercise the claim flow but never unlock access. Use a signed build
   against the isolated billing hostname and qualify on iPhone/iPad,
   macOS, tvOS, Android phones/tablets and Android TV as applicable.
   Confirm the price, D-pad access, two recipient fields, purchase
   cancellation, pending approval, receipt recovery after app termination,
   duplicate proof, cross-account rejection, repeat purchase with a second
   recipient, email delivery, claim, refund, and retention of a separate
   lifetime purchase. Check a buyer who already has a lifetime unlock.
   Verify a production-mode instance rejects sandbox receipts.
5. Keep the Apple webhook and native API paths scoped to the dedicated
   billing virtual host and existing billing socket. Apply the relevant
   Caddy or Nginx template. Disable webhook request body logging and retain
   the existing service sandbox. Check that `POST /account/v1/gift-order`
   and `/account/v1/gift-purchase` require a bearer session on enabled
   stores, and confirm the operator grant and reissue paths remain private.
6. Obtain store review and qualify a controlled live purchase and refund
   before turning on each production sales flag. To pause native sales,
   remove that store from `LIFETIME_NATIVE_GIFT_SALES` and leave it in
   `LIFETIME_NATIVE_GIFT_STORES` so existing purchases and refunds continue
   to process. Play consumes only after the order and token are durable.
   The worker retries registered pending purchases and checks Play's
   voided-purchase feed. If Play never supplies a token to the app before
   it closes, reopen with the original buyer account so the purchase query
   can recover it. Apple finishes only after backend confirmation.
   Monitor provider errors and mail delivery without exposing recipients,
   receipt tokens, or claim URLs.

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
An authenticated webhook or the recovery worker uses authoritative Stripe
payment verification to settle a web order. A success redirect cannot send mail or grant access.
Duplicates are handled atomically. The billing worker retries mail and
reconciles older pending sessions with Stripe when delivery was interrupted.
Expired or undelivered sessions clear their pending data. Stripe and Resend
continue to have their own receipt and mail retention policies.

Reverse-proxy only the exact `GET /gift`, `GET /gift/claim`,
`GET /gift/thanks`, `POST /gift/checkout`, `POST /gift/claim` and
`POST /gift/webhook/stripe` routes using the supplied Caddy configuration.
Do not rewrite or parse the signed webhook JSON before forwarding it. For native routes, apply the vhost template from the previous section. Both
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
  the standalone gift page after qualification. Follow the native steps above
  for in-app purchase activation.

## Support and rollback

Pause sales with `LIFETIME_WEB_GIFT_CHECKOUT_ENABLED=false`. Leave the web
gift feature, destination coverage, live mode, receipt verification and
claim signing configuration active so already-paid orders can be delivered,
claimed and refunded. Back up the account database and claim signing key.
Monitor Stripe event delivery and Resend accepted/bounced status without
logging recipient addresses, claim links, passphrases or webhook bodies.

An operator can reissue a still-unclaimed paid gift after confirming the
original buyer's order and the intended recipient outside the service. Use
the Pleazyng order UUID in Stripe Checkout metadata or the native
transaction’s verified order reference as `--order`. Run
`gift-seat.py --credential PATH --order ORDER_UUID --reissue-web` locally
with the existing private operator credential. Enter the corrected address
at the hidden prompt. Reissuing invalidates the prior link. Refund through the original storefront to the original buyer. A partial refund or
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
