# Billing security alerts and offline access

Keep production sales disabled until the provider and device checks pass. The production Accounts object sends aggregate alerts to the operator address in the Cloudflare secret `BILLING_ALERT_TO`. Use the existing Cloudflare notification recipient. Never set this binding on sandbox Workers. Keep the Resend sender and key scoped to transactional mail. No alert uses a request-supplied destination, customer data, transaction ID, exception, or URL.

Each app counts events in separate 15-minute windows. Alert at 12 rejected or throttled authentication requests, 10 accepted gift reservations, 5 server errors in the account object, or 3 failed gift fulfillment attempts. These counts exclude traffic rejected before the object. Each category can attempt one alert per hour per app. Delivery shares Resend with gift mail, so check provider status independently during an outage. A delivery failure leaves the pending gift in its retry queue. Never replay orders manually based on an alert.

Check Cloudflare traffic, error rates, and store and mail provider status first. Check that the approved rollout matches the affected store. For a suspected compromise, pause the affected store rollout, preserve evidence, and rotate affected credentials with the operator. Confirm the affected store is closed before resuming incident work. Keep raw body, token, claim link, and customer logging disabled. Cloudflare budget notifications cover account-wide usage and do not cap spend.

After 30 days without confirmation, a signed offline account grant or a cached native purchase requires a new check. Restore an existing purchase without buying again. An undated native flag requires verification on upgrade. A store SDK may return cached history. Offline clients cannot receive immediate refund notifications. Legacy unsigned account access retains its shorter three-day window.


## Accountless developer tips

The `/account/v1/tip` endpoint is available only when the current store's `BILLING_ROLLOUT` capabilities include `tips`. It rejects Authorization and Origin headers, applies the existing IP and bounded-body checks, accepts only the three app-specific tip SKUs, verifies the Apple transaction or Google Play purchase token with the configured provider credentials, and consumes Play purchases after verification. It returns only `verified` or `pending`. It bypasses the Accounts Durable Object and stores no receipt, token, account link or entitlement. Tip products are consumables and confer no app benefit.
