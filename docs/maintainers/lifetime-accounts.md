# Pleazyng lifetime accounts

Store downloads are free. The 31-day full-access trial starts locally on
non-Apple stores and via StoreKit's zero-price non-consumable on Apple.
Lifetime access costs USD 2.99 at the US base price where the store SKU is
configured. Display the storefront price, including local currency and tax.
Use the original trial start date when upgrading an existing installation.
Keep the Apple trial SKU `pleazyng_7_day_trial` and name it `31-day Trial` in
App Store Connect before submitting the new build.

## Buying and restoring

Customers may buy and restore through the local store without a Pleazyng
account. Purchases started while signed into a Pleazyng account are linked
after server verification on supported stores. To link an older purchase or
retry after an outage, use **Settings → Lifetime access → Pleazyng account →
Link a purchase from this store** on its original storefront. On another
device, sign in to the same Pleazyng account. Its live entitlement is
rechecked at startup, on resume and periodically. A previous successful check
now issues a signed lifetime grant for that account, storefront and app
installation. It remains available during an account-service or store outage,
including after restarting the app. It has no arbitrary offline expiry. A
confirmed refund, revoked session, account deletion or local sign-out removes
the grant when the app learns of it. Offline devices learn about remote
revocations when they next contact the service. Account sessions still expire
after a year; signing in again restores a valid lifetime entitlement without
another purchase. The local purchase uses its storefront's independent
restore and refund handling.

The app checks Ed25519 signatures and the account/store/installation binding
before restoring a grant from OS credential storage. Its trusted public key
is learned only from a successful authenticated response at the fixed HTTPS
account endpoint. The service creates its signing seed once inside the
private account database, and restores the same key after a restart. Include
that database in protected backups; do not delete or regenerate its signing
state to repair an unrelated service outage. Invalid signing state stops
startup instead of silently replacing the key. No additional deployment
secret is needed.

An unsigned cache from an older app/service keeps its original three-day
limit until a successful signed check upgrades it. A malformed grant or an
unsigned downgrade cannot replace a valid signed grant. Capability changes,
timeouts, rate limits and provider failures are not refund evidence. A
confirmed negative grant removes access in memory even when credential
storage is temporarily unavailable, and the next successful check persists
the revocation. As with any offline credential, a device whose storage cannot
be updated needs a successful subsequent check to persist that decision.

The account holds no Plex, Jellyfin or Emby credentials or library data.
Use a unique account name and passphrase and save both. Accounts have no
email address. The account service supplies a single-use recovery code at
registration; existing accounts can generate one after confirming their
passphrase. Save the account name and recovery code together in a password
manager. A recovery code resets a forgotten passphrase, revokes every old
session, and returns a replacement recovery code. The service retains only
the code's SHA-256 digest, bound to the account ID. It cannot display a lost
code. A signed-in customer who still knows their passphrase can replace it.

Changing a passphrase also rotates the recovery code and signs out all other
devices. Customers can revoke other sessions or all sessions after confirming
their current passphrase. These security operations preserve the account ID,
verified store claims and gifted access. Credential updates, old-session
revocation and replacement-session creation commit together; in-flight
requests checked against an older credential generation cannot restore an
old session. Existing persisted accounts upgrade without a schema migration.

The in-app account dialog supports sign-out and deletion; deleting an account releases its verified store claims for
relinking from the original accounts. Gifted access is removed on deletion.

## Store support

| Client | Existing native checkout | Source for account linking | Reads account unlock |
| --- | --- | --- | --- |
| iOS, iPadOS, macOS App Store, tvOS | StoreKit | App Store Server API checks a signed non-consumable transaction and current refund status | Yes |
| Google Play and Android TV | Play Billing | Android Publisher checks the one-time purchase token and product state | Yes |
| Fire OS Appstore | Amazon IAP | Amazon RVS checks the receipt ID and customer ID | Yes |
| LG webOS | Paymentwall | Existing dedicated billing service validates the recovery identity and queries the merchant Status API | After Paymentwall and Seller Lounge approval |
| Samsung Tizen | Samsung Checkout | Samsung DPI verifies the non-consumable invoice and cancellation state | Can be enabled after Seller Office review |
| Windows Microsoft Store | Microsoft durable add-on | Windows StoreContext Collections key and server-side Collections verification | After Partner Center association and native qualification |
| Roku | Roku Pay for transactional apps | SceneGraph account access and Roku Pay gift candidate. Store approval and signed device qualification remain open | Pending |

The account service starts disabled. Enable only the storefronts whose exact
download, trial, purchase, restore, refund and account-deletion paths have
been reviewed. Keep Apple's matching IAP available in its apps. The account
dialog has no payment links, promotion codes or alternate checkout.

[LG's webOS guide](https://webostv.developer.lge.com/develop/guides/in-app-purchase)
recommends Paymentwall. The repository's last merchant check recorded
incomplete onboarding, and the public LG entitlement endpoint returned 503
on 2026-11-30. Verify live Paymentwall activation, Status API access and a real
checkout/refund on LG hardware. Ask [LG Seller Lounge 1:1 QA](https://webostv.developer.lge.com/contact)
to review the exact player unlock and cross-store sign-in.

[Roku's catalog](https://developer.roku.com/dev/docs/product-catalog) supports
one-time products, with the publisher managing entitlements. Its
[certification criteria](https://developer.roku.com/dev/docs/certification)
require Roku Pay for transactional apps and on-device sign-in. Obtain
[Partner Success](https://developer.roku.com/en-ca/contact) confirmation on
classifying a lifetime personal-media player unlock and using an existing
Pleazyng entitlement. Keep Roku out of the advertised coverage until a
native client passes review.

## Billing service configuration

For the shared 1 GiB Timeways VM, use the
[Timeways handoff](timeways-billing-handoff.md). It uses a Unix ingress socket
and a UID-scoped firewall without changing the host's other listeners.

The last recorded Timeways account check was on 2026-11-30: public capability requests for
Amazon and Play returned 404, which means the account route is not mounted in
that checked configuration. This historical result does not establish the
current deployment state. Do not treat the healthy billing service or
Paymentwall sandbox as proof that cross-store accounts are enabled. Configure
and verify the selected store credentials first, enable only those providers,
then require `check-ingress.sh <store>` to return an available capability.

Deploy with the existing dedicated `-billing-only` service on
`https://billing.pleazyng.app`. Allowlist `/account/v1/capabilities`,
`/account/v1/register`, `/account/v1/login`, `/account/v1/logout`,
`/account/v1/delete`, `/account/v1/state`, `/account/v1/claim`,
`/account/v1/recovery-code`, `/account/v1/recover`, `/account/v1/password`,
`/account/v1/revoke-sessions` and
`/account/v1/microsoft-ticket` at the billing ingress. Reject all other account paths there. Keep request bodies,
Authorization headers and provider URLs out of logs.

The four security operations use POST JSON. `recovery-code` requires a live
bearer session and `password`; `recover` requires `handle`, `recoveryCode`
and the new `password`; `password` requires a live bearer session,
`currentPassword` and the new `password`; `revoke-sessions` requires a live
bearer session, `password` and `all` (false preserves the calling session).
Registration, password change and recovery responses include the new recovery
code once. A wrong current passphrase returns 400 without terminating the
valid session; a revoked or expired session returns 401. Recovery rejects an
unknown account and a wrong code with the same 401 response. Credential work
uses the existing per-IP and per-account rate limits and bounded PBKDF2 pool.

`GET /account/v1/state?store=<store>&offline=1&device=<64 lowercase hex>`
requests the signed state envelope. The device value is a random installation
identity generated and retained in the OS credential store; it is not a
hardware identifier. A client that omits `offline=1` keeps the original
`{"owned":true|false}` response. `capabilities` advertises `accountSecurity`
and `durableOffline` only for configured destinations. The app caps account
responses at 64 KiB, aborts timed-out requests, refuses redirects and never
stores a recovery code alongside its session.

Set `LIFETIME_ACCOUNTS_ENABLED=true` and set `LIFETIME_ACCOUNTS_STORES` to a
space-separated list of qualified connectors from `apple play amazon lg
samsung microsoft`. To add claim sources, configure the runtime secrets below.
They are never app build inputs. Mount the two key files read-only and ensure
the billing container's service UID can read them. Persist and back up the
billing volume, including `/data/lifetime-accounts.db`, with a consistent
volume snapshot or while the service is stopped.

| Settings | Verification |
| --- | --- |
| `LIFETIME_APPLE_KEY_FILE`, `LIFETIME_APPLE_ISSUER_ID`, `LIFETIME_APPLE_KEY_ID` | App Store Connect In-App Purchase key for the App Store Server API |
| `LIFETIME_PLAY_SERVICE_ACCOUNT_FILE` | Google service-account JSON with the Play Developer API and purchase access for this application |
| `LIFETIME_AMAZON_RVS_SECRET` | Amazon Appstore shared secret for RVS |
| `LIFETIME_SAMSUNG_APP_ID`, `LIFETIME_SAMSUNG_PRODUCT_ID`, `LIFETIME_SAMSUNG_SECURITY_KEY` | The Seller Office app, lifetime product and Samsung Checkout DPI request key |
| `LIFETIME_MICROSOFT_TENANT_ID`, `LIFETIME_MICROSOFT_CLIENT_ID`, `LIFETIME_MICROSOFT_CLIENT_SECRET_FILE`, `LIFETIME_MICROSOFT_PRODUCT_ID`, `LIFETIME_MICROSOFT_SKU_ID` | Microsoft Entra app associated to the durable add-on and exact Store SKU |
| Existing LG Paymentwall live settings | Same billing process with activated merchant and Status API |
| `LIFETIME_ACCOUNTS_GIFT_SECRET` | Optional 32 random bytes encoded as lowercase hex, held by the gifting operator |

The verifier accepts production claims only. Use provider fixtures in local
testing and separately verify live purchases, restore and refunds before
enabling the account experience for a storefront.

## Gifting

For buy-by-email through the optional standalone gift website, follow the
[consumer gifting handoff](consumer-gifting-handoff.md). This has separate
payment verification, single-use claims, and per-store rollout controls.

### Admin gifting

Where the sales terms and store approval permit gifting, provision a
complimentary seat or a seat with a settled external order through the
operator-only `POST /account/v1/gift` endpoint. Configure
`BILLING_ADMIN_SOCKET` in a mode-0700 directory. The endpoint is available
only on that socket. The Timeways handoff includes the local operator CLI. The recipient copies their account ID from the account
dialog. Send it with a unique seat order reference and the admin bearer
credential. For a bulk order, use a separate reference per seat. Retrying the
same request is safe. A refund uses the same account ID and order reference
with `revoke` set to true. Staging or selling seats is handled outside the app.
Do not expose the admin secret, operate this endpoint as a redemption code
service, or advertise paid gifting before the store approves the exact flow.

Apple and Google also provide offer and promotion codes for complimentary
store purchases. Redeem them through the issuing store and link the resulting
verified purchase through the normal flow.
