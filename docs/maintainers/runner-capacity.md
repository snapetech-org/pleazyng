# Available runner capacity

The December 2026 runner policy uses compatible ephemeral JIT and GitHub-hosted
capacity. The release, CI and Tizen workflows select their native platform pools
before starting expensive work. Control jobs stay hosted so an unavailable
private broker cannot strand selection itself.

## Dispatch controls

`runner_pool=hybrid` is the default: use an admitted, ready JIT platform with an
available slot when hosted allowance is unknown or exhausted; otherwise use its
compatible hosted runner. If private capacity is absent or stale, a compatible
hosted runner remains the fallback. `public` requests hosted capacity. `private`
requires observed JIT capacity and fails promptly if it is absent. The public
request retains the existing webOS storage exception: that workload needs the
verified Linux JIT storage budget until a compatible larger hosted class is
explicitly configured.

Apple selection defaults to `auto` and follows the fresh hybrid receipt. An
explicit `hosted` or `private` Apple choice overrides the general pool for that
platform, preserving a required runner or signing environment. No selection drops
required native architectures, Tizen, webOS or qualification suites. Native
formatting and small control/aggregation jobs retain their existing hosted
environments.

Only the owner's manual dispatch from this repository's main branch may use
the trusted JIT routes. Other refs and callers remain hosted; a version tag
does not imply that the broker has admitted its workflow ref. The broker
independently verifies actor, main ancestry, source gates, runner group, native
architecture and the exact run/job label before assigning a guest.

## Capacity receipt

`scripts/ci/runner_pool.py` consumes the `PLEAZYNG_RUNNER_CAPACITY` repository
variable published by the shared broker in `snapetech-org/packer`. The JSON
contains only schema version, repository, observation time, admitted workflows,
per-platform readiness, available slots and disk budget. It carries no host
addresses, credentials or runner registration data.

Observations expire after 180 seconds. Missing, malformed, future-dated or old
observations never establish private availability. A fresh optional billing
observation distinguishes free hosted capacity, allowed paid capacity and its
remaining allowance. Without that billing observation, standard hosted runners
for this public repository remain eligible and the report explicitly records
that billing state is unknown. Fresh admitted private capacity remains
selectable. A confirmed exhausted allowance is a different state from a failed
billing lookup.

The existing webOS job still checks its actual mounted workspace before
compiling. The selection precondition requires at least 60 GiB of reported
JIT storage budget; a label alone cannot satisfy it. Missing capacity now
produces a failed prerequisite with an explanation rather than an indefinitely
queued, unassigned job.

Each workflow retains a `runner-selection-*` artifact and a job summary showing
the selected pools and reasons. The release driver dispatches `hybrid` and
preserves explicit Apple choices; it can reuse successfully qualified older
public/private runs for the exact same source. The existing artifact-recovery
and source-provenance checks remain required when retrying unfinished work.

## Deployment and qualification

Deploy `gha_capacity_receipt.py` with the matching shared-broker and reviewed
Pleazyng job inventory updates. The broker needs write access to this one
Actions variable; a publication failure leaves ordinary hosted fallback usable
and does not stop active guests. Preserve active jobs when deploying: staging
new files is separate from reloading the broker at an idle boundary.

Source tests cover stale and malformed observations, budget exhaustion, mixed
platform readiness, explicit Apple choices, untrusted callers, Windows native
architecture selection and workflow dependencies. Those tests do not establish
live worker availability. Before a full release, inspect a fresh selection
artifact, verify assignment of the webOS job and record the run's exact source
SHA. Rerunning an older Actions run continues to use its older workflow source.
