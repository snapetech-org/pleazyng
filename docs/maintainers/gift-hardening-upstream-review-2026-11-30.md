# Gift hardening and upstream review — 2026-11-30

## Scope and source checkpoint

Reviewed Pleazyng `main` at `ed2cc3ecc07ee1ab75d945f32b106b9d12db82dc` against upstream Plezy through `b3d4e66da12e340c8653c777f85aef5bb777ad97`. The common audited checkpoint was `8310991fa14f0cbac9c71cfb494d028d4314c7ff`; the two commits listed below were the only upstream commits beyond it.

While this work was in progress, three additional commits landed on Pleazyng `main` and were integrated before delivery: reusable Connectors artwork (`1da20844d`), native Apple and Google Play gift purchases (`9d264df55`), and MoonlightWeb/Steam receiver improvements (`e0d308f5b`). The store-gifting work is relevant to the web-gift and billing paths here; the other additions remain as reviewed upstream `main` work and are included in final focused qualification where applicable.

## Upstream dispositions

| Upstream source | Disposition | Pleazyng result |
| --- | --- | --- |
| [edde746, b3d4e66](https://github.com/edde746/plezy/commit/b3d4e66da12e340c8653c777f85aef5bb777ad97), [issue #3150](https://github.com/edde746/plezy/issues/3150) | Adapted | Read the auto-play setting before taking the PiP shortcut. With auto-play disabled, completion keeps a non-countdown Play Next prompt waiting until the viewer returns. Added a regression test. |
| [edde746, 9182ac9](https://github.com/edde746/plezy/commit/9182ac99f5e352e679b53393a2765eefc1c04d68), [issue #3147](https://github.com/edde746/plezy/issues/3147) | Adapted | Room media end now completes the attached screen; credit skipping ends the shared room media, hosts complete immediately, guests wait for host navigation, and an already-ended room disables the redundant end action. Existing Pleazyng authority checks, completion latch, and control freeze are retained. |

## Gift payment hardening

Stripe assigns metadata to the Checkout Session and PaymentIntent separately. Pleazyng now correlates refund/dispute Charge events by retrieving the PaymentIntent named by the authoritative Charge and reading its order metadata. It verifies the PaymentIntent ID and, when expanded, its latest Charge ID before revoking. This avoids relying on Charge metadata that the checkout request does not explicitly set. The integration test deliberately leaves Charge metadata empty.

Gift sales and live payment configuration remain deployment-controlled; this change does not enable checkout or create live charges. The existing test/live separation, single-use claim token, refund revocation and independent purchased-access behavior remain intact.

## Verification

- `cd server && go test -race ./...`
- Focused Flutter widget tests for playback completion and Watch Together provider behavior.
- Dart formatter on changed maintained Dart files.

Live Stripe, mail delivery, and physical store qualification are outside this source-level review. See the [upstream source ledger](../../UPSTREAM_ATTRIBUTION.md).
