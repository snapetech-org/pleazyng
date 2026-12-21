# Pleazyng billing on Cloudflare

As of 2026-12-16, the `pleazyng-billing` Worker serves
`billing.pleazyng.app/*`. The LG Paymentwall sandbox stays separate from native store billing. A SQLite-backed Durable Object stores random session IDs,
expiry times and test delivery flags. Sessions expire after ten minutes and
the next checkout prunes expired rows. The table holds at most 2,000 sessions.
The sandbox table never stores accounts or production claims.

The test callback accepts only the configured Paymentwall source network
and a valid version 3 signature. Only positive test events for known,
unexpired sandbox sessions can change their delivery flag. Replays are
idempotent. The public health check reports Worker availability. Also test a
new sandbox checkout and poll its status to verify storage.

## Deploy and verify

1. Run `node --test *.test.mjs` here with Node 24 and Go installed.
   `go run render.go` renders the sandbox from the existing Go checkout
   template with placeholders. Keep its source and Worker tests in sync.
2. Provide `CLOUDFLARE_ACCOUNT_ID` and `CLOUDFLARE_ACCOUNT_API_TOKEN` via
   the deployment environment. Pipe the project key followed by the signing
   secret on two separate lines from the approved secret store into
   `python3 deploy.py` with Python requests installed. Disable shell tracing.
   Never place secrets in command arguments, source, logs or test fixtures.
   Use `--initial` only to create the SQLite class on the first upload.
   Uploads replace the script on any existing route. Keep previews and
   workers.dev disabled. Use the previous Worker version for code rollback.
3. Keep a proxied AAAA record at the discard address `100::`, a route
   for the entire hostname and fail-open disabled. No origin is required.
   Keep query logging off. Check Workers and Durable Objects usage alongside
   other applications sharing the free account. Exhaustion can interrupt
   checkouts and callbacks. No subscription upgrade is automatic.
4. Run `bash ../deploy/timeways-billing/check-ingress.sh` and `python3 smoke.py`. The latter fetches
   `/paymentwall/lg/sandbox`, reads the data-sandbox-uid attribute and requests
   `/paymentwall/lg/sandbox/status?uid=...`. Expect sandbox true and delivered
   false. An unsigned callback must fail, and entitlement must return 503.
   A provider-issued test transaction remains a separate release gate.

## Recovery and scope

The previous [Timeways installation](../../docs/maintainers/timeways-billing-handoff.md)
is cold standby. To revert, first verify its configuration and provider gates,
enable and start the billing socket and dedicated connector, verify tunnel
health and restore the proxied billing tunnel CNAME while the Worker route
still takes precedence. Only then remove the Worker route and repeat the
ingress and sandbox tests. Existing test sessions do not transfer.
Never start the old home connector for recovery.

## Native accounts and email gifts

This Worker owns only Pleazyng /account/v1/. Pipstead has moved to
snapetech-org/pipstead/server/cloudflare-billing. The cutover is complete. See that
repository's HANDOFF.md for route checks. Never transfer or delete the shared class.
Preserve `PLEAZYNG_APPLE`, `PLEAZYNG_PLAY`, `RESEND_KEY` and `GIFT_FROM` on
`pleazyng-billing`. Do not remove, replace, move or copy these bindings.
The dedicated Pipstead Worker receives independent credentials from the owner.
Keep the encrypted deployment secrets and the database signing seed intact.
Use the existing production script with `--keep-secrets --upgrade-v1` only
for the first migration from sandbox v1. Later uploads use `--keep-secrets`.
Do not restore a version without the Accounts class after this migration.

Use Worker secret bindings PLEAZYNG_APPLE and PLEAZYNG_PLAY. Each is a JSON object. Apple needs the In-App Purchase
private_key (PEM), issuer and keyId. Google needs client_email and private_key
from a purchase verification service account with consume permission for gifts.
Use distinct least-privilege keys, never release signing credentials.
Keep the store credentials separate from the rollout. Only after purchase,
refund, restore, deletion and account recovery checks, set the Worker secret
BILLING_ROLLOUT to a JSON map keyed by the exact store binding names. For
example, `{"PLEAZYNG_APPLE":"purchases"}` enables lifetime purchases on that
storefront. Legacy `"gifts"` mode still enables purchases and gifts after gift
qualification. Capability arrays can keep features independent, such as
`{"PLEAZYNG_APPLE":["tips"]}` or `{"PLEAZYNG_PLAY":["purchases","tips"]}`.
The `tips` capability verifies one-time consumables and does not issue access
grants. Gifts require RESEND_KEY (sending only, scoped to the sender domain) and
GIFT_FROM (verified sender). Replacing the map replaces all selections. Omitted
stores, malformed maps and unknown capabilities are disabled.
Never re-download or replace signing keys to change this map. Legacy flags
inside credential JSON do not enable sales. Rotate uploaded Google certificates
before their expiration dates in IAM. Verify their OAuth access before switching.
Turn gifts off before disabling a store so pending deliveries can finish.
Check provider acceptance and bounces. Do not log email links or receipts.

Lifetime access uses the store-localized price based on US$2.99. Use the app
name followed by _lifetime_unlock (non-consumable) or _lifetime_gift
(consumable). Create `pleazyng_developer_tip_small`,
`pleazyng_developer_tip_medium`, and `pleazyng_developer_tip_large` as
one-time consumables in App Store Connect and Play Console, with localized
titles and prices. Suggested US base tiers are $1.99, $4.99 and $9.99,
respectively. The app surfaces them in Settings under **Support
Pleazyng**, including for users who already have lifetime access. The sheet
states that tips do not unlock features. Google purchase verification needs
consume permission for tip SKUs as well as gifts. Test tips using the provider
sandbox before adding `tips` to a production rollout. Verify gift order IDs,
claim links, duplicate claims, retry after mail failure, refunds and offline
grant refresh separately. The production Worker accepts only production
transactions; the isolated sandbox accepts provider test evidence.
Do not enable live LG payments on these routes.

Apple explicitly allows in-app purchase tips for developers. Google's policy
does not require Play Billing for a direct creator tip only when 100% goes to
the creator and the payment grants no digital goods or services; this handoff
uses Play one-time products, so confirm the final payout structure and policy
fit before publication. A Play purchase option in Draft is not returned by the
Billing Library; activate it for sandbox testing only when the test build and
publishing account are ready. The publishing account is automatically a
license tester, so no tester list or group is needed. See [Apple's review
guidelines](https://developer.apple.com/app-store/review/guidelines/),
[Google Play's payments policy](https://support.google.com/googleplay/android-developer/answer/10281818),
and [Google's one-time product states](https://support.google.com/googleplay/android-developer/answer/16430488).

## Developer tip activation handoff

Tip code is in the app and Worker. It is **not live** until the store products
are active, the verifier credentials are confirmed, the Worker is deployed,
each store's rollout map includes `"tips"`, and a new app build is released.
This capability is separate from lifetime access, gifts, LG Paymentwall and
user accounts.

### Current provisioning status — 2026-12-19

- App Store Connect has all three SKUs as Consumable drafts with the suggested
  US prices and English (US) names/descriptions. They remain Prepare for
  Submission; they have not been added for review. Apple requires the first
  consumable to be submitted with a new app version containing the tip code.
- Google Play Console has the matching three one-time products, each with a
  `buy` purchase option active across 174 countries or regions, with prices
  generated from the suggested US base tiers. The Worker rollout remains
  disabled, so product activation alone does not expose a purchase flow.
- No Apple or Google sandbox transaction has been qualified, and the verifier
  permissions have not been confirmed. No app release has been made for tips.
- The checked production Worker has no `BILLING_ROLLOUT` binding. Its public
  capabilities and tip endpoints return 404, so it remains fail-closed. Recover
  the exact current rollout map from the approved secret record before making
  any change; secret values cannot be read back from Cloudflare.
- Play Console has active one-time products for lifetime unlock, lifetime gift,
  and all three developer tips. Internal testing has draft release 3.0.61
  (version code 221), but the track is inactive. The License testing page has
  the existing `Snape Tech billing sandbox` email list selected; the Pleazyng
  Alpha testers list and Google Groups option remain unselected. Do not change
  these settings or create an alpha cohort for emulator qualification.

Keep the production Worker rollout closed for now. Apple sandbox purchases can
use configured products before App Review approval; use a Sandbox Apple Account
with a development-signed build or a TestFlight build. Google's active `buy`
options can be qualified with the publishing account, which is automatically
license eligible, and a debug build on a Google Play emulator. Do not add a
tester list or group. Keep live rollout disabled until both stores pass
verification and the exact production rollout map has been confirmed. Apple's
first consumable submission must include a new app version containing the tip
code.

### Existing isolated sandbox Worker

Cloudflare already has a separate `pleazyng-billing-test` Worker at
`pleazyng-billing-test.snape.tech`. It uses its own `SandboxAccounts` Durable
Object, `ACCOUNT_LIMIT`, and test/verifier secret bindings. Its `sandbox.mjs`
entry point rejects other hostnames, requires the test header for account APIs,
uses Apple's Sandbox endpoint, and accepts Google test-purchase evidence. It
does not share production account storage.

On 2026-12-19, the active sandbox is Worker version
`bdc61e8c-55b4-4f75-a2c1-b362b3250f02` (deployment
`d9de9f7d-816a-4f8e-9d8b-52825d859646`). Cloudflare readback confirmed all
seven existing secret binding names, `SandboxAccounts`, `ACCOUNT_LIMIT`, the
test hostname, workers.dev disabled, and observability disabled. Live smoke
checks returned 204 from `/health`, 200 with `available`, `nativePurchases`,
`nativeTips`, and `nativeGift` enabled for a valid test pass, 404 for an invalid
pass, and 422 for an unsupported tip SKU. Production capabilities still
returned 404 and the production Worker remained on version
`caf748bc-0e1a-4f3c-9e8a-2b3eb7f112c5`. The sandbox `TEST_HASH` was rotated
before the emulator build; never record or print its pass value.

Deploy sandbox changes only with `python3 deploy-sandbox.py`; first inspect
`python3 deploy-sandbox.py --dry-run`. The script verifies the existing test
hostname, Durable Object, rate limit and required secret binding names, keeps
all `secret_text` bindings, and uploads `sandbox.mjs` plus its local modules to
the fixed `pleazyng-billing-test` target. It does not call the production
`deploy.py`, rewrite `BILLING_ROLLOUT`, alter production routes or enable
workers.dev. Keep the current test Worker version ID for rollback in Cloudflare
Workers → Deployments.

At runtime, the sandbox entry point enables `purchases` and `tips` for each
store in a valid sandbox rollout map, while preserving configured `gifts` and
other supported capabilities. An omitted store gets `purchases` plus `tips`;
an explicitly disabled store and a malformed map stay disabled. The normal
production `worker.mjs` does not use this sandbox-only merge. This lets the
isolated Worker qualify lifetime purchases and consumable tips without reading
or replacing the production rollout secret.

### 1. Create the products

For the Pleazyng app `org.snapetech.pleazyng`, create three **consumable**
products in App Store Connect and three matching **one-time consumable**
products in Google Play Console:

| Product ID | Suggested US base price |
| --- | ---: |
| `pleazyng_developer_tip_small` | $1.99 |
| `pleazyng_developer_tip_medium` | $4.99 |
| `pleazyng_developer_tip_large` | $9.99 |

Set localized prices and localized product titles. The listing should say
these are optional one-time tips and provide no feature or access benefit.
In Play Console, activate each `buy` purchase option before testing. In App
Store Connect, complete the product metadata and use a Sandbox Apple Account;
the products do not need App Review approval before sandbox testing.

### 2. Confirm provider credentials and deployment target

The verifier bindings belong to `pleazyng-billing`. For Apple, use the
App Store Server API's **In-App Purchase key**, not an App Store Connect API
management key. An Account Holder or Admin generates it under Users and Access
→ Integrations → Keys → In-App Purchase. `PLEAZYNG_APPLE` needs its private key,
key ID and issuer ID so the Worker can sign transaction-lookup requests for the
Pleazyng bundle ID. See [Apple's In-App Purchase key instructions](https://developer.apple.com/help/app-store-connect/configure-in-app-purchase-settings/generate-keys-for-in-app-purchases)
and [App Store Server API key authorization](https://developer.apple.com/documentation/appstoreserverapi/creating-api-keys-to-authorize-api-requests).

For Google Play, enable the Google Play Developer API and grant the verifier's
service account the documented Play Console permissions **View financial data,
orders, and cancellation survey responses** and **Manage orders and
subscriptions**. The Worker requests the
`https://www.googleapis.com/auth/androidpublisher` OAuth scope and calls
`purchases.productsv2.getproductpurchasev2` to verify each purchase and
`purchases.products.consume` to consume it. See [Google's service-account setup](https://developers.google.com/android-publisher/getting_started?hl=en),
[purchase lookup requirements](https://developers.google.com/android-publisher/api-ref/rest/v3/purchases.productsv2/getproductpurchasev2),
and [consume method requirements](https://developers.google.com/android-publisher/api-ref/rest/v3/purchases.products/consume).

The required grants are documented here; the live grants and key validity still
need confirmation against the actual verifier principals without exposing
their credentials. Do not move or replace the Pleazyng bindings, account
signing seed, or existing Play/Apple keys.

The native endpoint is
`https://billing.pleazyng.app/account/v1/tip?store=apple` or
`?store=play`. It accepts only the app's three tip SKUs and a store proof; it
does not accept account authorization, store a receipt, or create an
entitlement.

### 3. Merge the rollout capability safely

Record the existing `BILLING_ROLLOUT` map from the approved secret record before
editing it. Cloudflare secret values cannot be read back. Preserve every
existing store selection and add `"tips"` only for qualified stores. Examples:

- Tip-only: `{"PLEAZYNG_APPLE":["tips"],"PLEAZYNG_PLAY":["tips"]}`
- Keep lifetime purchases: `{"PLEAZYNG_APPLE":["purchases","tips"],"PLEAZYNG_PLAY":["purchases","tips"]}`
- Keep qualified gifts too: include `"purchases","gifts","tips"` for that store.

Legacy `"purchases"` and `"gifts"` string modes remain valid. Do not overwrite
the secret with an example map that drops current purchases or gifts.

Deploy the Worker using the established script in this directory:
`python3 deploy.py --keep-secrets`. Do not use `--initial` or
`--upgrade-v1` on the initialized production service. Keep previews and
workers.dev disabled and preserve the existing route. Update only the
`BILLING_ROLLOUT` secret through the approved Cloudflare secret workflow.

### 4. Qualify and release

Use two task-owned Android API 36 Google Play emulators. The Google Play
publishing account is automatically license eligible, so install the local
debug APK by ADB and use Google's test payment method. Do not create an alpha
cohort, select Google Groups, or enroll in a Play test track for this trial;
leave the existing license-testing configuration unchanged. The app's package
must remain `org.snapetech.pleazyng`, and its active Play products must be
published. Confirm the Play account used by the emulator is the publishing
account before testing.

The workflow's `mode=play-billing-sandbox` currently produces a signed release
AAB. Release builds intentionally ignore `BILLING_SANDBOX` and use the
production host, so that artifact is not a sandbox purchase build. For local
qualification, build a debug APK with `BILLING_SANDBOX=true` and a temporary
64-character `BILLING_TEST_PASS` whose SHA-256 matches the isolated Worker's
`TEST_HASH`. Supply the values with `--dart-define-from-file` from a mode-0600
file under task scratch. Never upload that APK or defines file; remove both
after the trial. The local command is:

```bash
python3 scripts/run_android_build.py flutter build apk --debug \
  --target-platform android-x64 --dart-define=SUPPORTER_MODE=iap \
  --dart-define=ENABLE_UPDATE_CHECK=false \
  --dart-define-from-file="$BILLING_DART_DEFINES"
```

`BILLING_DART_DEFINES` is a mode-0600 JSON file in task scratch containing
`{"BILLING_SANDBOX":true,"BILLING_TEST_PASS":"<temporary 64-hex pass>"}`.
The Worker's `TEST_HASH` must be SHA-256 of that pass. Keep the production app
release and `BILLING_ROLLOUT` closed.

### Emulator trial result — 2026-12-19

The earlier headless attempt is preliminary and does not count as the
requested visible trial. The first headed pair, `emulator-5582` and
`emulator-5584`, was created with `hw.keyboard=no`, so host keyboard input was
unavailable. The passkey QR shown on the purchase device requires a physical
authenticator over Bluetooth/NFC; it cannot complete an emulator-to-emulator
trial.

The active trial uses a fresh headed API 36 Google Play pair on the `kspld0`
desktop: purchase device `emulator-5586`
(`PleazyngBillingKeyedPurchase_20261219`) and restore device `emulator-5588`
(`PleazyngBillingKeyedRestore_20261219`). Both have `hw.keyboard=yes`, have the
same sandbox debug APK (`org.snapetech.pleazyng`, version 3.0.61 / code 221),
and have Pleazyng launched. Host keyboard input was verified on the visible
purchase emulator.

### Google account verification blocker — 2026-12-19

The owner-designated Google Play account was entered on `emulator-5586`, but
Google stopped sign-in at its “Confirm you're not a robot” verification and
then reported “Couldn't sign you in” because it could not verify account
ownership. The page directs the account owner to try later or use
`g.co/recover`. This is a Google identity-verification block, not a license
tester or Play track configuration issue. Do not keep retrying the emulator
sign-in or bypass Google's verification. Resume only after Google permits the
sign-in through its normal account flow.

No Google account was added to either emulator, and the saved password was not
submitted. Both clipboard selections used during the secure copy attempt were
cleared; the temporary `:11` X11 access grant was removed. No license tester
list, test group, Play track, or production billing setting was changed. No
Play purchase, restore, or consumable tip transaction has completed. The
visible emulator purchase/restore/tips trial remains unqualified.

The isolated sandbox API did pass the health, valid-pass capabilities,
invalid-pass, unsupported-tip-SKU, and production-closed checks listed above.
Automated Node coverage passed for sandbox capability defaults and mocked Play
lifetime purchase/restore, including restore across app accounts and revoke.
These checks do not replace Google Play Billing's store-side purchase and
consume qualification.

After Google account verification permits Play sign-in, create a sandbox
lifetime-account identity on the purchase device, buy
`pleazyng_lifetime_unlock` with Google's test payment method, verify it against
the sandbox Worker, and confirm access. On the restore device, sign into the
same Play account and Pleazyng lifetime account, then restore and confirm
access. Also exercise all three consumable tip products; each should verify
and consume without granting lifetime access.
Use local tests for gift delivery and failure cases that would send email;
never send a real message as part of this emulator trial.

In Apple and Google sandbox builds, confirm each localized product loads, a
successful purchase is verified by the Worker, a Google Play token is consumed
after verification, and retried transactions do not create access or account
records. Check wrong-app products, unsupported SKUs, invalid proofs, and a
store without the `tips` capability; each must fail closed. Do not log or
capture proofs, tokens, account headers, or request bodies.

The Settings tile opens the tip choices in IAP builds, including after lifetime
unlock. It does not appear on external-store builds without Apple/Google IAP.
Record each sandbox transaction, verifier result, Play consume result, and
emulator-to-emulator restore separately. Release updated Pleazyng binaries only
after the sandbox qualification passes.

### Rollback

Remove `"tips"` from the affected store's rollout array and redeploy the
Worker, preserving its other capabilities. This closes tip verification
without changing lifetime access or gift processing. No tip entitlement or
receipt data needs cleanup.

## Gift claim security

Recipients sign in only inside the installed app. In the lifetime account
screen, request a gift pairing code. Enter it on the HTTPS claim page from
the email. It is scoped to the app, store and current session. A newer code,
sign-out or session revocation invalidates it. Pairing expires after ten
minutes. The email link and pairing code are both needed. Neither is an
account password, a recovery code or a session credential. Do not send a
pairing code to support. Refresh access in the app after claiming.

The browser cannot call native account operations. The claim page removes
the link fragment from history immediately, uses a per-response CSP nonce,
and sends no credentials, referrers or third-party requests. Never enable
request-body collection or URL logging for this service. Preserve the
Worker's closed route on quota exhaustion. Keep live account and purchase
verification secrets out of previews and app signing workflows.
