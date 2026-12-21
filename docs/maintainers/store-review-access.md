# Store review access

Store pricing remains a 31-day full-feature trial followed by one USD $2.99
non-consumable lifetime unlock, wherever the distribution platform supports
billing. Free package channels remain free. Localized prices come from the store.

Android store builds support an explicitly disclosed **Store review access**
action in Settings > Pleazyng lifetime access and on the expired-trial screen.
It accepts an Ed25519-signed grant scoped to `org.snapetech.pleazyng` and the
`store-review` purpose. A valid grant enables all features until its expiration,
independent of the 31-day trial. It does not create a purchase, modify store
history, reset a trial, or write the lifetime ownership cache. The action is
absent when the public verification key is unconfigured.

Apple builds cannot redeem or load these grants. Validate Apple's native
StoreKit review/sandbox purchase and restore flow instead; do not promise
review access until that validation passes and paid agreements are active.

## Issuer setup

The Android store build steps use repository variable `REVIEW_ACCESS_PUBLIC_KEY`.
Only this public key is compiled into the app. Provision once on an authenticated
maintainer machine with Python `cryptography` installed:

```sh
python3 scripts/provision_store_review_access.py --output /private/task/path/review-code.txt
```

The command refuses to rotate an existing configured key, stores the issuing
key in GitHub secret `REVIEW_ACCESS_SIGNING_KEY`, stores the generated review
code in `STORE_REVIEW_ACCESS_CODE`, and creates an owner-only mode-0600 handoff
file. Never commit or log that file or either secret. The generated grant lasts
365 days. Renew it before expiration using the same issuer key; rotating the
public key would invalidate already distributed grants in new builds.

The optional `--emit-code` is for a trusted in-memory console-entry consumer,
never for CI logs or terminal display. No private signing key is printed.

## Google Play instructions

Provide the official public Jellyfin evaluation server as the media account:
`https://demo.jellyfin.org/stable`, user `demo`, empty password. Verify that the
demo is operational before each submission. Describe that it supplies sample
media, not customer accounts or hosted media provided by Pleazyng.

In App access, provide the private signed code and explain the two entry points
above. Google can activate it without a purchase, personal payment method,
account creation, or reliance on a trial. Disclose this review-only access
mechanism; it must never be a hidden behavior or triggered by reviewer detection.

Before sending a build for review, confirm its embedded public key matches the
configured key, redeem the supplied grant in that actual signed build with an
expired trial, restart, and check full access and purchase/restore availability.
Unit tests or secret-name presence alone do not complete this device validation.

## Amazon Appstore instructions

Check the release track and file extension before filling in **Testing
instructions**. Both tracks target Fire TV. Keep customer release notes separate.

### Vega OS (VPKG)

Build 221 had no Jellyfin form. For [Vega](../../vega/README.md) builds with
server sign-in starting at 222, use the following instructions.

> Launch Pleazyng on Vega OS. Select **Connect to Jellyfin**, then **Use public demo**.
> This fills **Server URL** with `https://demo.jellyfin.org/stable` and **Username**
> with `demo`. Leave **Password (optional)** empty. You can also enter these values
> manually. Select **Sign in**, choose a title under **Videos** and select
> **Play video**. Use **Play / pause** to pause and resume. Select **Sign out**
> when finished. No purchase, personal account or Quick Connect code is required.
> Sample videos come from Jellyfin's public evaluation server.

Verify demo login and sample playback before each submission. Check the
VPKG's remote navigation and playback on Vega hardware when available.
Keep the Fire OS APK directions separate.

### Fire OS (Fire TV APK)

> On the Pleazyng welcome screen, choose **Connect to Jellyfin**. Enter
> `https://demo.jellyfin.org/stable` in **Server URLs** and select **Find server**.
> If the TV opens **Quick Connect**, select **Cancel** to return to the sign-in
> form. Press Select on a text field to open its keyboard and Back to close it.
> Enter `demo` as the username, leave the password empty, and select **Sign in**.
> Open a sample library and play a video. The public Jellyfin evaluation server
> supplies the sample media. This path uses the app's built-in server sign-in.

Check that the demo accepts the login before each submission. Then follow the
same steps with the signed Fire TV APK intended for review and verify playback.
If the reviewer needs access beyond the trial, include a private signed review
grant only after verifying redemption in that APK. Use Amazon's sandbox to
qualify purchase and restore separately.

See [Amazon's Testing instructions guidance](https://developer.amazon.com/docs/app-submission/add-release-details#testing-instructions).
