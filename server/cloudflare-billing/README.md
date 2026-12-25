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

### Store qualification requirements

Tip code in the app and Worker does not activate a purchase flow by itself. A
store needs active products, valid verifier credentials, a deployed Worker,
and an approved rollout map before a new app build can expose tips. Keep live
store, account, simulator, runner, and Worker status in the
[billing qualification runbook](../../docs/maintainers/billing-qualification.md);
verify it again before each action.

The iOS Simulator LOCALTEST workflow exercises the real app's trial, lifetime
unlock, and each of the three tip purchase flows against the local
`.storekit` catalog. It checks the app UI and local transaction history; it
does not create an App Store-signed server transaction or qualify the Worker
Apple verifier or cross-device Apple restore. Apple does not allow a Sandbox
Apple Account to sign in on a simulated device, so App Store server
verification remains outside emulator qualification. No physical Apple device
or tester group is needed for the LOCALTEST flows. Google Play purchase
qualification uses the publishing account and task-owned Google Play
emulators; do not add tester groups or tracks. The Play test must cover each
active product, verification, token consumption, and restore on a second
emulator.

### Existing isolated sandbox Worker

Cloudflare already has a separate `pleazyng-billing-test` Worker at
`pleazyng-billing-test.snape.tech`. It uses its own `SandboxAccounts` Durable
Object, `ACCOUNT_LIMIT`, and test/verifier secret bindings. Its `sandbox.mjs`
entry point rejects other hostnames, requires the test header for account APIs,
uses Apple's Sandbox endpoint, and accepts Google test-purchase evidence. It
does not share production account storage.

Deploy sandbox changes only with `python3 deploy-sandbox.py`; first inspect
`python3 deploy-sandbox.py --dry-run`. The script verifies the existing test
hostname, Durable Object, rate limit and required secret binding names, keeps
all `secret_text` bindings, and uploads `sandbox.mjs` plus its local modules to
the fixed `pleazyng-billing-test` target. It does not call the production
`deploy.py`, rewrite `BILLING_ROLLOUT`, alter production routes or enable
workers.dev. Use Cloudflare Deployments to inspect or roll back a version; keep
live deployment IDs and readback results in the
[billing qualification runbook](../../docs/maintainers/billing-qualification.md).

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
qualification, build a debug Android APK or iOS Simulator app with
`BILLING_SANDBOX=true` and a temporary 64-character `BILLING_TEST_PASS` whose
SHA-256 matches the isolated Worker's `TEST_HASH`. Supply the values with
`--dart-define-from-file` from a mode-0600 file under task scratch. Never
upload the debug app or defines file; remove both after the trial. The Android
command is:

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

An iOS Simulator cannot sign in to a Sandbox Apple Account. The Apple
emulator-only suite uses Xcode StoreKit Testing with the task's local
`.storekit` catalog and labels results `LOCALTEST`; it covers the real trial,
lifetime unlock, and each tip button. Do not describe this evidence as App
Store sandbox server verification. The simulator app build and local catalog
are both required for these UI checks. A real App Store sandbox transaction
uses a development-signed app and a Sandbox Apple Account on a supported test
device. No TestFlight build, alpha tester group, or production rollout is
needed for the emulator tests. Do not sign out an existing production Apple
account.

### Qualification evidence

Automated Worker tests and local StoreKit tests do not replace store-side
purchase qualification. For Google Play, record the exact app source/build,
product, transaction result, Worker verification and consume result; verify
lifetime restore on the second task-owned emulator. For Apple, record the
`LOCALTEST` app UI and local transaction results, and keep App Store server
verification and cross-device restore marked unqualified. Confirm tip products
do not grant lifetime access. Test wrong-app products, unsupported SKUs,
invalid proofs, and a store without the `tips` capability; each must fail
closed. Never log or capture proofs, purchase tokens, account headers, or
request bodies.

Keep production rollout closed until the required store-side flows pass and the
exact existing rollout map has been confirmed. A change to the map must
preserve all already-enabled purchases and gifts. Apple's first consumable
submission must include a new app version containing the tip code. Keep dated
trial observations, live account/Worker state, simulator identifiers, and
runner status in the
[billing qualification runbook](../../docs/maintainers/billing-qualification.md)
rather than here.

### Apple sandbox broker policy

Packer PR #104 merged to `main` as
[01f1f154546729e3dc6c7067555bd4c62fad9a41](https://github.com/snapetech-org/packer/commit/01f1f154546729e3dc6c7067555bd4c62fad9a41).
Its broker policy recognizes the exact workflow ref
`snapetech-org/pleazyng/.github/workflows/apple-billing-sandbox.yml@refs/heads/main`.
That policy qualification covers routing only; it does not build Pleazyng or
qualify Apple server transactions.

The local StoreKit harness and app UI suite exercise a local `.storekit`
catalog, including lifetime and all three tip purchases. They do not sign in to
an App Store Sandbox Apple Account or qualify server transactions and the
Worker verifier. Keep live runner-group admission and current CI/host status in
the [billing qualification runbook](../../docs/maintainers/billing-qualification.md).
A production Worker rollout remains a separate authorization and qualification
step.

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
