## Runner policy — owner directive, 2026-12-04, reaffirmed 2026-12-10

Use available compatible GitHub-hosted and private ephemeral JIT capacity for
builds, tests, scans, packaging, releases and delivery. This supersedes the
November hosted-first policy and older JIT-only rules. Select from actual
availability, remaining hosted allowance and the job's OS, architecture, SDK,
storage and signing requirements. Never send a job to a known unavailable pool
or substitute a different architecture to get a green check.

Keep explicit public/private selection and automatic selection consistent
between CI, release, packaging and the shared JIT broker. An absent or stale
capacity observation is unknown, not a healthy private host. Retain hosted
fallback for compatible jobs; a powered-off Mac must not block unsigned Apple
packages or ordinary tests. Report an unavailable signing service separately.
The webOS source build currently preflights for 60 GiB under `RUNNER_TEMP`; only
select a runner that can satisfy that requirement. A standard hosted runner is
not a valid substitute until its measured capacity or the build footprint fits.

Consult the shared JIT inventory and admission implementation at
`snapetech-org/packer/scripts/shared-jit-runner-pool/` for private routes.
Coordinate workflow selectors with broker admission, preserving task-specific
ephemeral runners and the existing trust boundaries. A selector change alone
does not establish that a private job can execute. Preserve active builds and
other work; do not restart the broker while it owns running guests. A rerun
uses its original workflow revision, so qualify changed workflows on the new
source revision. Reuse verified immutable passing artifacts during recovery;
do not rebuild every platform for a delivery failure.

Public pull-request code runs without secrets and with minimal permissions.
Use GitHub-hosted disposable execution for untrusted code; never widen trusted
runner-group access to admit it.

## Build scratch and simulator preservation

On `kspld0`, use the mounted NFS/LVM share at
`/mnt/datapool_lvm_media/.codex-tasks/<task>/` for large release and test
scratch. Verify the host, mount and available space before writing. Record
retained output paths and clean task-owned outputs only after their consumers
exit. Preserve installed iOS simulator runtimes and devices when reclaiming
space; use task-scoped cleanup or the network share instead.

## CodeQL — owner directive, 2026-11-21

Keep GitHub CodeQL default setup enabled for this repository. The owner has
withdrawn the 2026-10-30 organization-wide disable and explicitly requires
CodeQL to stay on. Do not disable CodeQL or remove its workflow/checks. Correct
any live instruction, workflow comment, ledger note or check that says CodeQL
is disabled or forbidden. CodeQL jobs follow the runner policy above:
compatible GitHub-hosted runners, no secrets and minimal permissions for public
pull-request code.

## Worktree and stash hygiene — owner directive, 2026-11-21

Create task worktrees only under `/home/keith/Documents/code/task-worktrees/`
or a task-scoped scratch root; never inside this checkout (including
`.dart_tool/`) or inside a build output directory. At task end, commit or
hand off the work, then remove the worktree with `git worktree remove` and
run the task's cleanup helper. Prefer a commit on a detached worktree to
`git stash`. `scripts/maintainers/worktree_hygiene.py report` is the
read-only inventory; follow `docs/maintainers/worktree-hygiene.md` for archival,
review and removal.

## Release coverage — owner directive, 2026-11-05

Versioned GitHub releases include Android, Amazon Fire OS, PS5, Linux
x64/arm64, Windows x64/arm64, universal macOS, iOS, tvOS, Tizen, and webOS
artifacts. PS5 assets are required starting with v3.0.62; historical releases
before that remain valid without them. The PS5 package uses the unique
PPSA98637 title ID. Fix failed platform builds and validate their outputs; do
not omit a platform to get a green run without the owner's explicit approval.
A published release missing a required platform is incomplete. Keep artifact
provenance and qualification truthful.

The complete build published on GitHub is the successful core release. Treat
notification, store and package-channel delivery failures as separate follow-up
work. Repair or retry those lanes against the existing immutable artifacts;
preserve core success and avoid another all-platform build for a delivery error.

## Dolby Vision/FEL and experimental features — owner directive, 2026-11-09

### Internal playback — owner directive, 2026-12-09

Dolby Vision playback, FEL processing and automatic compatibility recovery must
stay inside Pleazyng. Do not launch Kodi/CB1, switch to an external player
session, or package an external-player bridge to satisfy this requirement.
Preserve the embedded DV/FEL engine and its compatible HDR/SDR recovery paths.
Native Dolby Vision HDMI output remains unfinished until the embedded player
implements and verifies it; an HDR10/PQ output or an external handoff does not
qualify as native Dolby Vision HDMI output.

Include implemented experimental Dolby Vision/FEL paths and HDR/SDR tools in
normal builds for compatible platforms. Dolby Vision/Profile 7 FEL playback is
automatic and enabled by default, with persisted runtime Settings overrides and
automatic fallback to the best supported native, compatible base-layer or server
route when the preferred path is unavailable or fails. Do not require a separate app build, compiler flag, manual
engine replacement, or prior device qualification to make an implemented
experiment available. Ship the required native components and verify packaging;
a toggle without its implementation does not satisfy this requirement.
A missing preference must enable automatic DV/FEL; preserve explicit Off and
manual conversion choices. Keep compatibility fallback enabled by default and
report actual layer use, output and qualification status accurately. This
supersedes the earlier default-off Dolby Vision directive.

The normal-build inclusion rule also applies to implemented NPU/neural experiments: include their
native filters, compatible provider runtimes and models in normal releases.
Playback → Motion smoothing → Neural is the persisted opt-in; Off remains the
default. Runtime hardware/stream availability and accurate provider diagnostics
remain required, without a device-qualification or build-time inclusion gate.


## Dart generation and formatting

Use `scripts/format_dart.sh` for maintained Dart source and `scripts/format_dart.sh --check` to verify it. Regenerate translations and model outputs with `scripts/codegen.sh`; preserve those canonical outputs instead of formatting generated files manually.

## Repository identity — owner directive, 2026-11-08

The canonical repository is `snapetech-org/pleazyng` and the authoritative local
checkout is `/home/keith/Documents/code/pleazyng`. The old `PlezyNG` GitHub URL
redirects to this same repository; do not recreate a repository at the old name.
The local `plezyng` path is a compatibility symlink for existing tools and cached
absolute paths. Use the canonical path for new work. Upstream remains
`edde746/plezy`; published tags, binaries and signed provenance retain their
original identities.

## Upstream source attribution

When Pleazyng gathers or adapts an idea, report, discussion, patch, rejected
request, issue, pull request, or commit from upstream Plezy, update
`UPSTREAM_ATTRIBUTION.md` and the user-facing changelog in the same change.
Record the originating upstream URL, the upstream author’s GitHub handle, the
kind of source, and the behavior brought into Pleazyng. Say that the person
contributed or suggested it to the upstream project and that Pleazyng
independently adapted, integrated, or verified it. Never imply that the person
contributed directly to, endorsed, or participated in this fork.

Credit closed, unmerged, superseded, and rejected upstream records when their
code or ideas materially informed the fork. Before a release, audit every new
upstream reference in commits, release-note fragments, and changelog entries
for an author link and originating issue, PR, or commit link. Missing source
credit is a release-note defect and must be fixed before publication.

If an upstream record informs a maintained plan, roadmap, partial
implementation, or unresolved investigation, add it to a clearly labeled
planned/not-yet-shipped section. Preserve a reviewed disposition for captured
records that are withdrawn, superseded, inapplicable, or still unreviewed;
never turn source credit into a claim that unfinished behavior shipped.

Feature guides and implementation records must include a short **Upstream
sources** footer when an upstream record materially informed the feature.
Link the original PR, issue, report, discussion or commit and the upstream
author, describe its relevant scope, and link `UPSTREAM_ATTRIBUTION.md`.
Keep proposal/report credit distinct from implementation and qualification;
do not attach unrelated records to new downstream features.

## Branch consolidation — owner directive, 2026-11-09

Keep `main` as the only local branch and the steady-state branch on `origin`.
Use detached worktrees for isolated tasks. Integrate reviewed changes into main
and push promptly; retire merged or explicitly superseded task/PR branch names.
Before removing a checked-out branch, wait for active Git/build consumers,
verify its final tip is on main or explicitly accounted for, and detach the
worktree at that identical commit. Preserve its files, index, caches and evidence.
Do not remove worktrees or unique work merely to reduce a branch count.

The `upstream` remote is the separate Plezy project. Track its `main` only;
its feature branches are not Pleazyng work to merge or delete automatically.
Keep upstream attribution requirements when actually adapting upstream work.

## aerynOS publication and qualification — owner directive, 2026-11-09

The owner explicitly restored aerynOS as an actual downstream publication target,
including a working recipe, native installation and QA. This supersedes earlier
exclusion and review-only scope. Preserve truthful candidate/qualified status,
source provenance and historical evidence. Publish independently after native
qualification; official aerynOS repository acceptance is a separate matter.
Do not submit AI-authored contributions where the project's policy forbids them.
