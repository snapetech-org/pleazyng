# December 10 podcast background review

The source snapshot came from a paused worktree at
`434268497109e3aa5e5f44e90e070f1f64061b0c`. The task owner explicitly authorized
recovering only the eleven podcast-scoped files after their timestamps and HEAD
remained unchanged. Source bytes were checked before and after the complete
capture. The source worktree and index were left untouched. The committed
[source receipt](source_snapshot_receipt.json) records each captured SHA-256,
base-file SHA-256 and exact unified-diff SHA-256. It records provenance, not an
assertion that the recovered work was already correct.

Review found and repaired the following before accepting the recovered code:

- Legacy metadata-only opt-ins were silently upgraded on profile startup. Only
  an explicit foreground settings save now grants the broader permission.
- Consent did not bind download/notification/cleanup rules or a revision.
  Changed and replaced consent now invalidates a running worker.
- Cancellation was checked only between requests. A deadline and authorization
  watchdog now close feed transports and byte writers, including loss of the
  required unmetered connection.
- A forced OS refresh ignored the persisted minimum interval. Normal scheduled
  passes now honor it, and mixed authorized/legacy subscriptions retain both
  permitted paths.
- Download bytes were charged after success. Reserving them before each attempt
  prevents crash/retry cycles from resetting a daily budget.
- A foreground manual download could write the same partial as another engine.
  Foreground priority now interrupts and joins the shared worker lease first.
  Profile deletion uses that boundary and a durable tombstone as well.
- The recovered automation fixture had no valid feed endpoint, so its setup
  failed before reaching any behavior. Fixtures now use valid sources and real
  independent SQLite worker connections for cross-engine cases.
- Teardown tests manually closed the database while asynchronous ownership
  retirement was still pending. They now await the controller's shutdown.

The added `podcast_background_consent.dart` separates the authorization contract
from worker startup and foreground automation. No catalog or generated file is
part of this scoped code change; the shared localization change updates the
existing background title and explanatory text before publishing.

## Validation

The following command passed 30 tests on December 10, 2026:

```sh
flutter test --no-pub --concurrency=1 \
  test/sources/podcast_worker_lease_test.dart \
  test/sources/podcast_background_automation_test.dart \
  test/sources/offline_retention_test.dart \
  test/sources/source_controller_startup_test.dart
```

The tests exercise completed offline files, byte-budget reservation, low storage,
mid-transfer revocation and deadline cancellation, Wi-Fi-to-cellular transition,
manual-file retention, automatic-file rotation, two independent SQLite engines,
foreground takeover, profile deletion, tombstones, consent scope/replacement,
lease crash expiry and startup profile changes. The 16 background automation tests also pass with
`--dart-define=APPLE_STORE_RESTRICTED=true`. Maintained-source formatting passes
and focused Dart analysis reports no issues.

Device qualification is still separate: OS scheduling after suspend, force-stop
and reboot; actual native transfer resumability; vault accessibility while the
device is locked; notification permission and delivery; and desktop scheduler
installation in each distribution. No physical-device result is inferred from
the local Flutter/SQLite tests.
