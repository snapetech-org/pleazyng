# OverDrive library integration

OverDrive access requires an approved Discovery/Circulation integration and
credentials for the participating library. The code does not supply those
credentials or establish production approval. No live authorization, borrowing,
refund, or deployment was performed while implementing this flow.

## Confidential-client relay

Use an explicitly configured HTTPS Pleazyng relay. Set its existing
`OAUTH_BASE_URL` to its public HTTPS base, and set `OVERDRIVE_LIBRARIES_FILE`
to a private JSON file readable only by the service account (mode 0600).
The relay never exposes the client secret to the app. A file can contain up
to 100 approved libraries, each with a stable ID:

```json
[
  {
    "id": "your-library",
    "name": "Your Library",
    "websiteId": "100300",
    "clientId": "issued-by-overdrive",
    "clientSecret": "issued-by-overdrive",
    "integration": true,
    "brand": "libby"
  }
]
```

The values above illustrate the schema; they are not working credentials.
Use `sora` branding for school collections. Set `integration` to false only
for credentials approved for production. Invalid or publicly readable files
disable the OverDrive relay; validation messages never include file contents.
An absent file leaves these optional routes disabled. This is separate from
the first-party, code-only MAL broker.

The relay implements the provider's [hosted QR/browser authorization
flow](https://developer.overdrive.com/api-docs/authentication/qr-code-authentication):
`/device/initiate`, followed by a server-side code exchange and token refresh.
Library card/PIN entry occurs on OverDrive's page. The browser callback state
and the app's poll capability are separate random values. Polling sends the
capability in an Authorization header. A result is delivered once; cancel,
timeout, and successful delivery remove its in-memory credentials. Sessions
expire after ten minutes. Request bodies, codes, tokens, and authorization
headers must remain out of access and error logs, including at the proxy.

Mount `/auth/overdrive/libraries`, `/start`, `/result`, `/refresh`, `/cancel`
and `/callback` beneath the same relay. The app-facing routes reject browser
Origin headers and query parameters. Callback pages have no external content
and send `Referrer-Policy: no-referrer`. Upstream exchanges use a fixed HTTPS
origin, bounded responses, no redirects and a limited concurrency pool.
Only a confirmed `invalid_grant` refresh error ends a patron session; provider
failures and an operator's invalid client credentials remain retryable.

## Provider limits and qualification

The [Patron Information
API](https://developer.overdrive.com/api-docs/circulation-apis/patron-information)
returns the authenticated user's collection token, including Advantage access.
Retrieve it for the current session; do not hard-code or persist a collection
token. Use the documented [Search
API](https://developer.overdrive.com/api-docs/discovery-apis/search) and
[Library Availability
API](https://developer.overdrive.com/api-docs/discovery-apis/library-availability)
for the catalog and the current borrowing decision.

The documented [Checkouts
API](https://developer.overdrive.com/api-docs/circulation-apis/checkouts)
provides an OverDrive fulfillment page where the patron chooses a format and
opens the title. It does not promise an unrestricted EPUB/PDF/audio file for
Pleazyng to import. Preserve that fulfillment boundary; do not label an
external browser handoff as an in-app loan reader or automatically retain a
loan beyond its authorized period. Kindle returns use the provider's return
path rather than an unsupported early-return request.

Before claiming production availability, complete the provider's
[application and implementation
review](https://developer.overdrive.com/getting-started/application-process),
test approved integration credentials, and verify sign-in, refresh, Advantage
catalog selection, availability changes, checkout, holds, fulfillment, returns,
and sign-out on supported devices. The mock-provider tests verify protocol
and security behavior; they do not qualify a library or production credential.

## Consumer flow and recovery coverage

The normal OverDrive screen lists configured participating libraries, opens the
provider-hosted sign-in by button or QR, restores the profile-encrypted session,
and searches the patron-specific catalog with format and availability filters.
Catalog pages retain at most 25 titles at a time. Loans show titles and expiry;
holds show readiness and queue information. Borrow, return and hold changes
require an explicit action. A ready hold can be checked out even when the
general catalog has no copy available. Fulfillment remains the provider’s
supported reading page. Manual patron tokens and reserve IDs are confined to
**Advanced partner integration**, outside the ordinary journey.

The signed-in session and both network clients are closed when the source
profile changes or locks. Refreshes serialize, rotated credentials are saved
privately, provider outages retain the session, and verified revocation clears
it. Tests cover shared refresh, relay isolation, independent browser/app
authorization capabilities, sign-out during refresh and profile teardown during
authorization. Authorization ownership is checked again after secure-vault
protection and before the credential transaction commits. Canceling a pending
sign-in retires its provisional session, and a replacement sign-in waits for
credential removal; an older callback or cancel cannot replace or revoke the
newer session. Delayed-vault, canceled/superseded callback and replacement-sign-in
regressions cover those boundaries. The complete Go server suite passed with the race detector.
Recovered source was copied read-only from the paused December 10 checkout;
`overdrive-recovery-source.json` records the reviewed snapshot hashes.
