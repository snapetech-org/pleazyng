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

### Current provisioning status — 2026-12-23

- App Store Connect has all three SKUs as Consumable drafts with the suggested
  US prices and English (US) names/descriptions. They remain Prepare for
  Submission; they have not been added for review. Apple requires the first
  consumable to be submitted with a new app version containing the tip code.
- Google Play Console has the matching three one-time products, each with a
  `buy` purchase option active across 174 countries or regions, with prices
  generated from the suggested US base tiers. The Worker rollout remains
  disabled, so product activation alone does not expose a purchase flow.
- Apple App Store sandbox purchase and tip qualification remain outstanding.
  Apple currently documents that a Sandbox Apple Account cannot sign in on a
  simulated device; completing an App Store sandbox purchase requires a
  physical iPhone or iPad. The user-requested emulator-only trial can use
  Xcode StoreKit Testing with a local `.storekit` catalog. Those transactions
  are signed by Xcode and exercise local app behavior, but not the App Store
  server or the sandbox Worker's Apple verifier. Keep these qualification
  results separate. See [Apple’s sandbox setup](https://developer.apple.com/documentation/storekit/testing-in-app-purchases-with-sandbox)
  and [StoreKit testing guidance](https://developer.apple.com/documentation/storekit/testing-in-app-purchases-with-storekit-testing-in-xcode?changes=_8_2&language=objc).
- The visible iOS Simulator was used only to inspect startup on an older
  v3.0.61/code 222 app from source `36d47b1b`; it was not a current tip
  qualification build and no Apple billing transaction was attempted there.
  The v3.0.63 StoreKitTest UI capture run ended cancelled before any steps
  (`runner_id: 0` in run `51380134271`). That public-hosted workflow is designed
  to capture Xcode StoreKitTest UI and screenshots; it does not qualify Apple's
  App Store sandbox server or the sandbox Worker round trip. A development-
  signed Simulator app with `BILLING_SANDBOX=true` does not make sandbox
  account sign-in available; the test pass only authenticates requests to the
  isolated Worker.
- The checked production Worker has no `BILLING_ROLLOUT` binding. Its public
  capabilities and tip endpoints return 404, so it remains fail-closed. Recover
  the exact current rollout map from the approved secret record before making
  any change; secret values cannot be read back from Cloudflare.
- Play Console has active one-time products for lifetime unlock, lifetime gift,
  and all three developer tips. The License testing page was read on
  2026-12-22 and still has the existing `Snape Tech billing sandbox` email list
  selected; the Pleazyng Alpha testers list and Google Groups option remain
  unselected. The 2026-12-23 emulator qualification used the publishing account
  and did not change Play Console tester, group, track, or rollout settings.

Keep the production Worker rollout closed for now. Apple's configured products
can be tested before App Review with a development-signed build on a physical
iPhone or iPad and a Sandbox Apple Account. The emulator-only iOS run uses
Xcode's local StoreKit Testing and does not qualify the App Store server or
Worker verifier. Google's active `buy` options can be qualified with the
publishing account, which is automatically license eligible, and a debug build
on a Google Play emulator. Do not add a tester list or group. Keep live rollout
disabled until each store's required verification passes and the exact
production rollout map has been confirmed. Apple's first consumable submission
must include a new app version containing the tip code.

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

An iOS Simulator cannot sign in to a Sandbox Apple Account. For emulator-only
app-flow checks, use Xcode StoreKit Testing with the task's local `.storekit`
catalog and label the result `LOCALTEST`; do not describe it as App Store
sandbox or Worker verification. The signed simulator build described above is
not a substitute for this local catalog. A real App Store sandbox purchase
requires a development-signed app on a physical iPhone or iPad. No TestFlight
build, alpha tester group, or production rollout is needed for the emulator
test. Do not sign out an existing production Apple account.

### Emulator trial result — 2026-12-19

The earlier headless attempt is preliminary and does not count as the
requested visible trial. The first headed pair, `emulator-5582` and
`emulator-5584`, was created with `hw.keyboard=no`, so host keyboard input was
unavailable. The passkey QR shown on the purchase device requires a physical
authenticator over Bluetooth/NFC; it cannot complete an emulator-to-emulator
trial.

The most recent visible trial used a headed API 36 Google Play pair on the
`kspld0` desktop: purchase device `emulator-5586`
(`PleazyngBillingKeyedPurchase_20261219`) and restore device `emulator-5588`
(`PleazyngBillingKeyedRestore_20261219`). Both have `hw.keyboard=yes`, have the
same sandbox debug APK (`org.snapetech.pleazyng`, version 3.0.61 / code 221),
and had Pleazyng launched. Host keyboard input was verified on the visible
purchase emulator. These devices are no longer attached; see the current retry
status below.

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

### Retry status — 2026-12-21

`adb devices -l` reported no attached devices on `kspld0`, and neither
`PleazyngBillingKeyedPurchase_20261219` nor
`PleazyngBillingKeyedRestore_20261219` appears in the available AVD list. The
pre-existing `SnapeBillingPlay36` AVD was left untouched.

The saved Agent VM Remmina connection was opened and xrdp created the intended
visible Xorg session on display `:11`; its status and screenshot were verified.
The browser-session tool opened on `:10` instead of `:11` and was closed without
sign-in. Chrome was then launched from the visible `:11` desktop. The normal
Google flow showed the `keithsnapetech@gmail.com` Proton Pass passkey and
advanced to Google's optional recovery-contact screen. After skipping that
optional step, Play Console returned to its account chooser; a direct Console
URL returned to the same chooser. No authenticated Play Console session was
established, and no product, license-testing, test-track, group, or rollout
settings were inspected or changed. No password was entered in this retry.

On 2026-12-22, `node --test *.test.mjs` passed all 23 Worker tests, including
mocked Play lifetime restore and tip verify/consume behavior. The live sandbox
`/health` route returned HTTP 204, and production Play capabilities returned
HTTP 404. No Worker deploy or secret mutation was made. These checks do not
replace the visible store-side purchase, restore, and tip qualification, which
is still outstanding.

### Visible emulator smoke — 2026-12-22

Two fresh API 36 Google Play AVDs were created on the visible `kspld0` desktop:
purchase device `emulator-5570`
(`PleazyngBillingPurchase_20261222`) and restore device `emulator-5572`
(`PleazyngBillingRestore_20261222`). Both have `hw.keyboard=yes`, reached the
Android home screen, and launched `org.snapetech.pleazyng` to its startup screen.
The installed debug APK is the retained v3.0.61 / version-code 221 artifact
built from commit `0abff0c1076615b7015a33f7f08acd64b9c0bff9` on 2026-12-19.
It predates later Android and app changes on `main`; this is a visible startup
smoke only and does not qualify the current `main` build or any store purchase.

No Google account was added to either new emulator, and no sign-in was
attempted in this pass. No Play product purchase, restore, or consume was
attempted, and no transaction result was captured. Do not retry the
owner-account emulator sign-in until Google permits it through the normal flow
described above. No license tester,
group, track, product, Worker, or production rollout setting was changed. The
store-side purchase, restore, and tip qualification remains outstanding.

After Google Play Console retains an authenticated session through Google's
normal account flow, create a sandbox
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

### Initial visible emulator state — 2026-12-22

The current task-owned API 36 Google Play pair is visible on the Agent GUI VM
display `:11` with working host keyboard input:

- Purchase: `emulator-5554` / `PleazyngBillingPurchase_20261222`.
- Restore: `emulator-5556` / `PleazyngBillingRestore_20261222`.
- Both have `org.snapetech.pleazyng` version 3.0.62 (version code 223), from
  source commit `fa05536aaec869bf3c65cb435c09897394c901f9`.

The authenticated Play Console was inspected using the designated publishing
account. All five one-time products (`pleazyng_developer_tip_small`,
`pleazyng_developer_tip_medium`, `pleazyng_developer_tip_large`,
`pleazyng_lifetime_gift`, and `pleazyng_lifetime_unlock`) have one active
`buy` purchase option. The three Canadian tip prices shown were CAD 2.89,
CAD 6.99, and CAD 13.99. The existing `Snape Tech billing sandbox`
license-testing list is selected with one user; the Pleazyng Alpha testers list
and Google Groups remain unselected. No Play Console setting was changed.

At this earlier point, the purchase emulator's normal Google sign-in had
accepted the account password and was waiting for 2-step approval on the
account's Pixel 8. The owner subsequently approved it and Play sign-in
completed; this is historical state, not the current qualification result.
Before that approval, Pleazyng reported purchases and tips unavailable, and
`Restore lifetime purchase` produced no visible state change. The restore
emulator did not have a Play account. No store transaction had completed yet.

### Pre-qualification UI follow-up — 2026-12-22

No Google sign-in was retried after the Pixel 8 2-step challenge. On the
purchase emulator, Settings → Support Pleazyng showed the active 31-day trial,
the message that purchases are unavailable until the device is signed in to
Google Play, and “In-app tips are unavailable right now.” Tapping
`Restore lifetime purchase` again produced no visible state change. The restore
emulator remains on the signed-out welcome screen. These are UI and
availability checks only; no store transaction, purchase verifier result, Play
consume result, or emulated cross-device restore completed.

The purchase AVD first launched with 2 GiB of configured RAM and repeatedly
logged Dart out-of-memory errors while Pleazyng remained on its splash screen.
Restarting this task-owned AVD with 4 GiB of runtime RAM let Pleazyng load.
Both task-owned AVDs and their keyboard/mouse-enabled mirrors remain visible on
the Agent GUI VM display `:11`; their scrcpy tunnels use separate ports. No
Play tester list, group, track, product, Worker setting, secret, or production
rollout was changed.

The production Worker rollout and secrets were not changed. Cloudflare's
authenticated API-token list was inspected; it contains no active token named
`Pleazyng billing sandbox deploy temporary`.

### Later visible Google Play sandbox trial — 2026-12-22

The owner-approved Play sign-in completed on the purchase emulator. A fresh
Pleazyng launch initialized Play Billing with the signed-in account and loaded
the active products. The installed debug build is still version 3.0.62 (code
223), from source commit `fa05536aaec869bf3c65cb435c09897394c901f9`. The
purchase AVD has one Google account; the restore AVD has none.

- **Lifetime unlock:** `pleazyng_lifetime_unlock` loaded at the localized
  price CAD 4.19. Google Play displayed its “Test card, always approves” order
  and “Payment successful.” After restarting Pleazyng, Settings → Support
  Pleazyng displayed “Thanks! You have lifetime access to every Pleazyng
  feature.” This qualifies the native Play purchase and local store-history
  refresh. No in-app lifetime account was signed in, so the separate sandbox
  account claim/import route was not exercised.
- **Small tip:** `pleazyng_developer_tip_small`, CAD 2.89. The test card
  completed, and Pleazyng displayed “Thank you for supporting Pleazyng.”
- **Medium tip:** `pleazyng_developer_tip_medium`, CAD 6.99. The test card
  completed, and Pleazyng displayed “Thank you for supporting Pleazyng.”
- **Large tip:** `pleazyng_developer_tip_large`, CAD 13.99. The test card
  completed, and Pleazyng displayed “Thank you for supporting Pleazyng.”

Each order was explicitly marked by Google Play as a test order with no charge.
The tip success message follows the isolated Worker returning `verified`; its
Google verifier consumes an unconsumed Play token before returning success.
Lifetime access remained visible after all three tips, which grant no access.
No receipt, purchase token, account header, or request body was recorded.

### Live Worker readback — 2026-12-23

Read-only Cloudflare API inspection during the visible emulator trial confirmed
that `pleazyng-billing-test` still serves 100% of version
`d4f5dd1a-2615-42d2-a3a6-a6485427ad5c` from deployment
`ba4f8261-0da1-4df0-b07d-2a2268c88164`. Its custom domain is enabled,
workers.dev is disabled, and its `SandboxAccounts` Durable Object,
`ACCOUNT_LIMIT`, `BILLING_ROLLOUT`, Play/Apple verifier, and test-hash bindings
are present. Logs and traces are disabled. The public sandbox `/health`
endpoint returned 204.

The production `pleazyng-billing` Worker still serves version
`caf748bc-0e1a-4f3c-9e8a-2b3eb7f112c5` on `billing.pleazyng.app/*` with its
existing account, sandbox, and rate-limit bindings. Its settings still have no
`BILLING_ROLLOUT` binding, and the public Play capabilities endpoint returned
404. Workers.dev, logs, and traces are disabled. No Worker, route, binding, or
secret was changed during the trial.

### Current-source Worker and supporter tests — 2026-12-23

On source `97e71865d`, `node --test *.test.mjs` in this directory passed all
23 tests. Coverage includes sandbox lifetime restore, Play tip verification and
consumption, Apple Sandbox-only transaction handling, store rollout isolation,
and fail-closed production routes. The live sandbox `/health` endpoint returned
204; production capabilities and tip endpoints both returned 404. No Worker,
route, rollout, or secret was changed for this retest. These automated checks do
not replace provider-issued transactions; the visible Play results above remain
the store-side qualification, and Apple server verification remains outstanding.

On source `d0a25f9d`, the focused Flutter supporter suites also passed all 62
tests:
`test/widgets/supporter_sheet_test.dart`,
`test/services/supporter/supporter_service_test.dart`, and
`test/services/supporter/app_store_trial_test.dart`. They cover the lifetime
offer, restore UI, tip gating, purchase errors, and Apple trial disclosure with
test stores. These are app-side automated tests, not live Apple StoreKit or
App Store sandbox transactions.

At the end of this 2026-12-22 trial, the emulated cross-device restore was
still unqualified: the restore AVD was not signed into Google Play, and the
same Pleazyng lifetime account was not linked on both devices. This was
completed on 2026-12-23; see the follow-up below. Apple sandbox transactions
remain outstanding. No alpha tester list, Google Group, Play track, production
rollout, or production secret was changed.

### Emulated account claim and cross-device restore — 2026-12-23

The owner-approved two-device trial used the visible purchase and restore AVDs
with the same Play account on each and the same sandbox Pleazyng lifetime
account. Both ran the installed debug build v3.0.62 (code 223). The sandbox
account credentials and one-time recovery code were saved in Proton Pass; no
credential or recovery code is recorded here.

- **Purchase AVD:** `Link a purchase from this store` linked its existing
  `pleazyng_lifetime_unlock` Play purchase to the sandbox Pleazyng account. The
  account screen confirmed “Lifetime access is linked to your Pleazyng
  account.”
- **Restore AVD:** after signing into the same Pleazyng account, the same store
  link action confirmed the lifetime purchase on this device. Settings →
  Support Pleazyng displayed “Pleazyng unlocked for life” and access to every
  Pleazyng feature.
- **Tips:** the small (CAD 2.89), medium (CAD 6.99), and large (CAD 13.99)
  developer tips were each purchased on the restore AVD. Google Play showed
  “Test card, always approves” and explicitly said each order was a test order
  with no charge. Each flow returned to Pleazyng without a billing error, and
  lifetime access remained visible.

This qualifies the emulated Play lifetime claim and cross-device restore flow,
plus repeat sandbox coverage of all three consumable tips. No alpha testers,
groups, tracks, production Worker settings, routes, or secrets were changed.
No receipt, purchase token, account header, account name, or request body was
recorded. The platform-qualified result is for Google Play's test sandbox;
Apple sandbox transactions remain outstanding.

### KSPLD0 JIT Play bundle — 2026-12-24

GitHub Actions run [51481511908](https://github.com/snapetech-org/pleazyng/actions/runs/51481511908)
completed successfully on the KSPLD0 local JIT runner from source
`c773eec2e25963839f5e79bfe2958817959449b9`. The retained `android-variant-play`
artifact contains `pleazyng-android-play.aab` (SHA-256
`f28244c7d9b388dc89e7083b95390ce61b0305563d1e69db7bf4cf0c1442e3d6`). The
build, Play DEX optimization, and package-size checks passed; the bundle
contains all three developer-tip product IDs.

Despite the workflow mode name `play-billing-sandbox`, this artifact is a
release AAB. Release builds ignore `BILLING_SANDBOX` and use the production
host, so this run did not exercise sandbox purchases. The AAB was not uploaded
to Google Play or a test track, and no Worker or rollout setting changed. The
2026-12-23 emulator results above remain the Google Play sandbox qualification.

### Apple sandbox tester prepared — 2026-12-24

Created one Sandbox Apple Account in App Store Connect and confirmed it appears
after reloading Test Accounts. It uses the Canada storefront and the email
alias `keithsnapetech+pleazyng-sandbox@gmail.com`. Its generated password is
saved in Proton Pass as `Pleazyng Apple Sandbox Tester`; keep the password out
of this repository. This is a sandbox account, not a TestFlight tester. No
alpha group, TestFlight group, production Apple account, product, route, Worker
secret, or rollout setting was changed.

The MacBook Air's existing `Pleazyng Billing iPhone 18 Pro Max` simulator
(iOS 27.0, UDID `10FBB72E-197C-452D-BFD5-A7C8E411A58D`) is booted, but still
has the older v3.0.61/code 222 app. No current debug build was installed and
no Apple StoreKit Sandbox purchase was attempted. Apple documents that an iOS
Simulator cannot sign in to a Sandbox Apple Account, so this emulator cannot
qualify a real App Store sandbox transaction. The dedicated NFS-backed Apple
workflow needs 4 GiB local APFS and 40 GiB free on the kspld0 NFS export; the
previously measured 16 GiB local and 1.4 TiB NFS capacity meet those space
requirements. The workflow has not run because its exact workflow path is not
yet admitted to the private Apple runner group.

For Apple emulator-only checks, use Xcode StoreKit Testing on an iOS Simulator.
The dedicated `pleazyng-tips-localtest.storekit` catalog and XCTest flow query
all three consumable tip products and create one local transaction for each.
This covers StoreKit product lookup and local transaction creation only; it
does not exercise Pleazyng's tip UI or Worker verification. The private Apple
billing workflow now schedules this check after its signed sandbox app build;
it remains blocked until that workflow is admitted. Xcode's
local StoreKit does not sign in to the Sandbox Apple Account, produce App
Store-signed transactions, or verify the Worker round trip. Repeating the local
test on a second Simulator does not qualify cross-device App Store sandbox
restore.
Keep those server-sandbox gates open. The completed Play emulator trial above
covered lifetime account restore and all three tips using Google's sandbox.
No TestFlight build, alpha testers, or tester group is part of these emulator
checks. Do not use KSPLS0 as runner capacity; its documented memory faults can
corrupt writes.

The billing simulator uses a dedicated NFS-backed build workflow. It
places sources, the Flutter cache, temporary files, and Xcode DerivedData on
the kspld0 export and requires 40 GiB free there. It accepts 4 GiB local APFS
for the already-installed macOS and Xcode toolchain, so the measured 16 GiB
local and 1.4 TiB NFS capacity qualify for this route. This does not change
the space requirements of the other local-Xcode workflows.

The repository secret `BILLING_DART_DEFINES_JSON` is populated from the
`Billing TEST build` Proton Pass item. The builder enforces
`BILLING_SANDBOX=true`, verifies the pass against the isolated Worker, and
removes its mode-0600 staged define file when the build process exits. The
temporary App Store Connect API key file is also removed on normal completion
and handled build failure. A successful app, receipt, and private build logs
are retained under
`/Volumes/p/runs/pleazyng-apple-billing-simulator-<run-id>-<attempt>/`; normal
build scratch and caches are then removed. Keep the retained output only
through the planned simulator trial, then discard it with
`scripts/stores/apple_billing_sandbox_scratch.py discard` using its recorded
run ID, attempt, and source SHA.

### Apple sandbox CI admission status — 2026-12-24

Packer PR #104 remains a draft. Its earlier automatic policy run and manual
retry (runs `51594074610` and `51594206495`) failed before any step started.
Those runner-ID-0 startup failures did not execute policy tests and did not
establish that private JIT requires GitHub-hosted runner spend.

The earlier Packer PR head `8b3734bc8a1fdd83bc70bd6f26d58e24b695c65c`
passed private validation: trusted-owner dispatcher run `51615424528` launched
validation run `51620508942`, which completed shared broker policy tests, Linux
ARM64 Mac JIT worker tests, shell checks, and Packer formatting. This used
private JIT capacity; no GitHub-hosted runner minutes were needed. That evidence
predates the current trigger and policy edits.

Validation run `51636518644` for exact PR head
`1489623a9d55e4b7bee53d91170f5fc7dcf74e1e` failed because the shared broker
policy test step exceeded its five-minute timeout. The policy suites reported
402, 14, 26, and 18 passing tests before the timeout; the app was not built or
tested. Packer PR #104 now has commit
`b4eac14a372c8bea2d4d1f18851165490399b7c8`, which raises that step's timeout to
ten minutes for both private and public validation. Trusted-owner dispatcher
run `51640106505` completed, and the `Packer owner PR validation` check passed
for this exact revision. This qualifies the corrected Packer policy path; it
does not build Pleazyng or run its Apple Simulator test. No GitHub-hosted test
fallback was selected.

Packer PR #104 is still open as a draft, so the exact
`pleazyng/.github/workflows/apple-billing-sandbox.yml` reference has not yet
been applied to the live `private-apple-builds` group. The Apple sandbox
workflow has not been dispatched. At the latest live check, ChaptarrNG run
`51489650035` was still queued for that group. The registered Apple runner was
online and idle, but the queued job means the group has not reached the required
drained boundary. Preserve that job and wait before changing live group scope.
The repository secret is configured, and
the corrected workflow stages it securely and preserves the signed app,
receipt, and private build logs as qualification evidence. After the private
Apple workflow scope is active, run the simulator trial and three-tip LOCALTEST
StoreKit checks. Apple does not allow Sandbox Apple Account sign-in on an
iOS Simulator, so this local test cannot qualify App Store server transactions
or the Worker Apple verifier. No Apple App Store sandbox transaction has
completed, and the production Worker rollout remains closed.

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
