# Billing qualification runbook

Snapshot checked 2026-12-24 23:54 UTC. These are operational observations;
recheck live state before any deployment, rollout or release action. No store,
Cloudflare secret, license-test, track or rollout setting was changed during
this check.

## Google Play

The authenticated Play Console app is `org.snapetech.pleazyng`. On 2026-12-24,
the console showed five one-time products. Each of the three developer tips
has an active `buy` purchase option, with the US prices shown below:

| Product | US price | Console state |
| --- | ---: | --- |
| `pleazyng_developer_tip_small` | $1.99 | Active |
| `pleazyng_developer_tip_medium` | $4.99 | Active |
| `pleazyng_developer_tip_large` | $9.99 | Active |
| `pleazyng_lifetime_unlock` | $2.99 | Active |
| `pleazyng_lifetime_gift` | Not checked | Active |

The tip descriptions say they are optional one-time developer tips and do not
unlock features. No Play test group, track or license-tester configuration was
created or changed. The Play publishing account is the intended license tester.

An earlier task session reported a Play Sandbox trial on two emulators covering
lifetime purchase, all three tip products and restore on the second emulator.
The checkout has no immutable evidence bundle linked for that run; archive and
recheck the retained task output before using the result as release evidence.
The local scratch folder `/tmp/pleazyng-billing-emulator-trial-20261222/`
contains two AVD configurations, an APK, screenshots and emulator logs; it has
not been curated into an immutable qualification record.

## Cloudflare

Read-only Cloudflare inspection on 2026-12-24 found:

- `pleazyng-billing-test` serves `pleazyng-billing-test.snape.tech`, with the
  `SandboxAccounts` Durable Object and `ACCOUNT_LIMIT` rate limiter. Its
  deployed version was `d4f5dd1a`; logs, traces, previews and workers.dev were
  off.
- `pleazyng-billing` serves `billing.pleazyng.app/*`, with the production
  `Accounts` and `Sandbox` Durable Objects. Its deployed version was
  `caf748bc`; logs, traces, previews and workers.dev were off.
- The isolated sandbox `/health` endpoint returned HTTP 204. `python3
  smoke.py` passed the public sandbox, session-storage and payment-gate checks.
  `node --test *.test.mjs` passed all 23 Worker tests, and
  `python3 deploy-sandbox.py --dry-run` validated the sandbox-only upload plan.

Verifier and rollout secret values were not read or changed. The production
`BILLING_ROLLOUT` map cannot be recovered from Cloudflare; get the approved
current map from its secret record before any update. Preserve existing
purchases and gifts when adding `tips`. Do not use the isolated sandbox's
automatic tip capability as proof that production tips are enabled.

## Apple

Commit `b9a4107cc2070adc5cd58aca4b3575688f60ee0b` added simulator UI cases for
the trial, lifetime unlock and each tip. Its Native static analysis run
`51687625747` passed. The Apple billing simulator workflow was not run: the
private MacBook runner was offline when checked on 2026-12-24. The workflow
requires that private Apple runner; wait for compatible local capacity before
dispatching it.

When run, the Xcode `LOCALTEST` cases exercise the real app UI and local
StoreKit transactions. They do not qualify App Store Server verification or
Apple cross-device restore. App Store product status and verifier permissions
remain unverified in this snapshot. No Apple Sandbox transaction or production
rollout is claimed.

## Next gates

1. Recheck current `main`, CI runs and runner availability. Do not reuse release
   results from an older source SHA as qualification for current `main`.
2. When the private Apple runner is online, run
   `.github/workflows/apple-billing-sandbox.yml` from current `main` and retain
   its LOCALTEST evidence attachments.
3. Keep Apple server verification and cross-device restore marked unqualified
   until a supported Apple Sandbox device flow is actually completed.
4. Before production rollout, verify the existing rollout map through its
   approved secret record, confirm verifier grants, and preserve every active
   store capability while adding `tips` only for stores that passed their
   sandbox gates.
5. Release an app build only after its required store and Worker gates pass.

See the [billing handoff](../../server/cloudflare-billing/README.md) for the
product setup, sandbox procedures, rollout merge and rollback steps.
