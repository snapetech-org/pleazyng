# Interactive application QA coverage

The dated entries below record historical runs. Use [the current QA instructions](headless-qa.md)
for dispatch from main. Old branch names and workflow inputs identify past runs only.

## Goal

Inventory every user-reachable screen, menu, control and primary workflow in
Pleazyng. Exercise those interactions headlessly against the actual app on each
supported platform and build form, fix failures in focused commits, and retain
evidence tied to the tested source and artifact. A surface is complete only
when its applicable platform lanes pass or have a specific, evidence-backed
hardware, account or service blocker. Widget tests, package checks and successful
builds do not count as user interaction coverage by themselves.

This is a tracked multi-platform goal. The Android release gate below is its
first execution milestone, not a claim that every screen or platform has been
covered.

## Latest execution checkpoint — 2026-12-26 04:17 UTC

The QA branch is pushed through `edc86ccf7`. Product fix `a3190a0a9` keeps
media-detail Back controls as one labeled accessibility action; exact-source
Linux requalification is pending.

Android phone run `51891652846` used the developer artifact from build run
`51871703147` with the updated flow suite at `e9170ffe3`. Fresh install,
onboarding, library browse, search, playback, and downloads passed. The profile
and Settings flow reached Subtitle Styling, then the Android emulator vanished
while Maestro was tapping that control. The following Back flow failed because
ADB no longer saw the emulator. Evidence is retained at
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/ci/51891652846-phone-failure/`.
This is an unresolved emulator/app hang; no app crash or final screenshot was
captured.

Android API 28 run `51885792816` failed after tapping the E2E Guest profile;
the screenshot still showed Switch Profile. The release artifact came from
product source `cb2857f93`; the emulator remained available and no app crash was
detected. Evidence is retained at
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/ci/51885792816-api28-evidence/`.
This profile-switch result still needs an exact-source rerun.

Fire TV run `51885602217` passed install, launch, remote navigation and eight
of nine interaction flows. The last flow could see Log out in the account
panel, but its `below: Settings` selector did not match the hierarchy label
`Account\nSettings`. Commit `edc86ccf7` uses the unique visible Log out action
directly; requalification is pending. Evidence is retained at
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/ci/51885602217-firetv-evidence/`.

AerynOS qualification `51887088318` reached movie details but the Linux
accessibility tree omitted Back even though its arrow was visible. The app fix
is in `a3190a0a9`; it still needs a Linux artifact built from that source and
native requalification.

Public QA build run `51892289033` is building source from `e9170ffe3` with
`action=build`, `runner_pool=public`, and WebOS excluded because the required
60 GiB capacity is not verified. Its exact-source Linux, Windows, Android,
macOS and tvOS artifacts are not complete yet. Earlier dispatch `51891665816`
failed request validation because the WebOS input defaulted on; all platform
jobs were skipped, and it produced no artifact. iOS simulator run `51892395805`
is separately building the simulator app from QA source with the app fix
present; it has not reached interaction results. Fire Tablet run `51885772128`
completed with an Android ANR during the fresh-install authentication flow.
The retained screenshot shows “Pleazyng isn't responding”; the log records an
input-dispatch timeout after 5.0 seconds, 65–74% guest CPU pressure, and 213
skipped frames. The hosted ARM64 tablet emulator uses QEMU TCG, and its boot
took about 5 minutes 41 seconds. This is a real failed UI run with emulator
starvation as a candidate cause; an exact-source rerun is still needed before
assigning the defect to app code. Full evidence is retained at
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/ci/51885772128-firetablet-evidence/`.
Automotive run `51888102391` remains active on earlier QA source and is being
preserved.

The matrix remains open. No platform is considered interactively qualified
from package or build success alone.

## Latest execution checkpoint — 2026-12-26 00:17 UTC

The QA branch is pushed through `9ac595626`. Product source remains
`cb2857f93ef23a5290f788c1440711e4f09935ed`; the latest app changes are still
QA tooling and interaction flows.

Build run `51838896390` completed with conclusion `cancelled`, after its Play,
developer, Fire TV, Fire Tablet, Linux x64/arm64, Tizen ARM, Vega and PS5 jobs
completed successfully. Windows x64/arm64, macOS, iOS, tvOS and Android
Automotive did not produce qualified packages; WebOS was skipped because its
60 GiB workspace capacity was not verified. The completed developer, Fire TV
and Fire Tablet artifacts are being exercised on headless hosted emulators:
Fold `51868648374`, phone `51868648296`, Fire TV `51868648211`, Fire Tablet
`51868648264`, and universal Pixel Tablet `51868705999`. The first four are
running or queued; Pixel Tablet is running. API 28 run `51863276318` failed
after onboarding, browse, search, playback and downloads passed. Its captured
profile flow tapped `E2E Guest` but remained on Switch Profile with Maestro
still active. The screenshot and logs are retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/ci/51863276318-terminal-evidence/`.
This is an open Android 9 profile-switch failure; its root cause is not yet
established.

AerynOS run `51866486486` reached H.264 playback and failed because the pause
comparison included a transient player overlay. Comparing the recorded
screenshots only within the stable video region measured a 15.98% seek change
and 0.00% paused-frame change. Commit `9ac595626` narrows that comparison and
adds overlay and moving-frame regressions; the focused AerynOS suite passed
5/5. Candidate stage `51869136384` succeeded at the exact tooling head, and
native qualification `51869871423` is active. The earlier qualification
`51868549772` stopped at the producer/tooling-head guard because its candidate
had been staged before the fix; it did not run the app.

The first iOS retry `51868793565` correctly rejected the stale simulator app
from `51853079536`: that artifact's embedded product-source SHA differs from
the selected build. A fresh iOS simulator app is now building from QA head
`9ac595626` in run `51869957120`; this is the first run to exercise the QEMU
Colima fix. No iOS interaction result is claimed yet. Cross-platform native CI
`51854876186` remains pending at its tvOS native lane.

All current lanes remain incomplete until the relevant UI flows pass. Full
desktop UI on Linux, Windows and macOS, tvOS UI, Tizen device UI, WebOS, Vega,
PS5 and Automotive interaction coverage remain open, along with the missing
build outputs above.

## Previous execution checkpoint — 2026-12-25 23:38 UTC

The QA branch is pushed through `345359c65`. Product source remains
`cb2857f93ef23a5290f788c1440711e4f09935ed`; the recent changes are QA tooling
and interaction flows.

Native AerynOS qualification `51863504278` failed after reaching the movie
details page. The retained screenshot shows a rendered Play button, but
full-screen OCR missed its small label; there is no confirmed app defect.
Commit `0267196f3` adds a screenshot-gated click that verifies the movie title,
details-page labels, and the button-shaped region before clicking. Focused
AerynOS tests pass 44/44. Candidate stage `51865848288` is active at tooling
`0267196f3`; because a later QA-only commit advanced the branch, stage again at
the current head before its qualification run. Linux remains unqualified.

Android phone run `51863276125` failed when the connector flow asserted that
the Stremio-compatible add-ons card was visible immediately after selecting
Cloud streaming. The retained capture shows the Connectors page and an
offscreen card list, not an app crash or missing route. Commit `345359c65`
scrolls to that card and back to the category row, with a contract test for the
sequence; Maestro/workflow tests pass 46/46. Re-run the phone lane after the
producer build closes. Fold run `51863276224` was canceled after its first
onboarding, browsing, and search flows passed; it is not a qualification.
Fire Tablet `51863276191` and API 28 `51863276318` remain active.

Fire TV `51863276202` and universal Pixel Tablet `51863276250` failed before
emulator work because the producer run was active during their artifact gate.
Their evidence is retained and both need fresh runs after the producer closes.
Android Play package recovery remains active as attempt 7 of build run
`51838896390`. Successful developer, Fire TV, Linux x64/arm64, Tizen ARM, Vega
and PS5 artifacts remain available. Windows, Android Automotive, macOS, iOS and
tvOS package jobs are canceled or absent. WebOS remains blocked by its
unverified 60 GiB workspace requirement.

iOS/iPadOS interaction run `51853079536` is installing its verified simulator
app; no interaction result is claimed yet. Cross-platform run `51854876186` is
still qualifying tvOS native components. Desktop, tvOS UI, Tizen, WebOS, Vega
and PS5 UI lanes remain open. The goal remains open.

## Latest execution checkpoint — 2026-12-25 22:41 UTC

The QA branch is pushed through `1b8debec2`. The product source under test is
`cb2857f93ef23a5290f788c1440711e4f09935ed`; all later changes in this checkpoint
are test harness, workflow or evidence changes.

The API 28 lane now runs the full core flow suite, catalog and media flows,
offline and playback recovery cases, language and track-selection regressions,
and profile regressions. Its hosted job checks out the exact product source for
the app while loading flow files and runner code from the current QA commit.
Focused Maestro and workflow-contract tests passed 47/47.

The aerynOS run `51855743987` reached the movie detail screen, where the saved
screen showed the Play control with its audio-format subtitle. The harness had
required an exact accessible name and missed the multiline label. Commit
`af58d4887` matches the first line; the focused aerynOS tests passed 38/38 and
the aerynOS runner tests passed 3/3. Evidence is retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/ci/51855743987-failed-evidence/`.
Two exact-tooling reruns are active: `51857815761` rechecks the same immutable
older Linux app from `c57e80ecefd14507e1de4a1290f96530ff67379d`, and
`51858766817` qualifies the current `cb2857f93` Linux x64 artifact.

The `cb2857f93` build run `51838896390` has successful developer, Fire TV,
Linux ARM64, Linux x64, Tizen ARM, Vega and PS5 artifacts. The current attempt
is rebuilding the missing Fire Tablet variant. Android Play and Automotive,
Windows x64/arm64, macOS, iOS and tvOS package jobs still need targeted builds.
The build run's runner receipt marked webOS unavailable because it could not
verify the required 60 GiB workspace. This task avoids the `kspld0` JIT broker
while the owner is gaming; a hosted WebOS lane needs its own measured-capacity
route.

iOS/iPadOS workflow `51853079536` is still building its simulator app from
`28fb1fcb3`; no interaction result is claimed yet. Hosted cross-platform CI
`51854876186` is still running its Flutter, Android JVM/native, Windows native
and Apple native checks; no failed job has been reported. The successfully
staged current-source Linux package is run `51858365125`.

The goal remains open. Current-source Fold, phone, Fire TV, Fire Tablet,
universal Pixel Tablet, Automotive and API 28 interactive runs are still
needed, as are full desktop UI flows on Linux, Windows and macOS, tvOS UI,
Tizen device UI, WebOS, Vega and PS5 interactive qualification. Builds and
native tests do not close those app interaction lanes.

## Previous execution checkpoint — 2026-12-25 20:41 UTC

The QA branch is pushed through `0c2d5dde1`. The current app source is
`cb2857f93ef23a5290f788c1440711e4f09935ed`; since that commit, the product
paths under `lib`, `android`, `ios`, `macos`, `windows`, `tvos`, and `linux`
have no changes. QA flows and tooling have changed, so evidence still records
the exact tested app and harness source separately.

The corrected aerynOS harness waits for the rendered Video Playback route and
sends actual QMP wheel events. Run `51843602906` confirmed those events move
through Audio, Quality, Subtitles, and Seek & Timing, then failed because the
fixed 16-tick limit did not reach Advanced lower on the page. Its screenshots
and diagnostics are retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/ci/51843602906-failed-evidence/`.
Commit `0c2d5dde1` now scrolls until the target appears or repeated screenshots
show the page stopped moving. The focused Python suite passed all 34 tests.
The earlier failure `51841248412` and its diagnostics remain under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/ci/51841248412-failed-evidence/`.
Candidate stage `51845138762` is active for tooling `0c2d5dde1`; the next
qualification will use verified release app source
`c57e80ecefd14507e1de4a1290f96530ff67379d`.

Build run `51838896390` is from product source `cb2857f93`. Its iOS release
job failed before build steps because no hosted runner was acquired on two
attempts; the second annotation is retained at
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/ci/51838896390-runner-acquisition/build-ios-attempt2-annotations.json`.
The Android developer/package job is being rerun alone in attempt 3. Successful
Linux, Linux ARM64, PS5, Vega, and Tizen validation artifacts remain available;
the WebOS route was observed unavailable because the runner lacked the required
60 GiB. This is not a complete release matrix.

Current-source interactive work is still active: iOS run `51841370607` is
building a simulator app from `a95c5073c` for iPhone and iPad. The product
paths match `cb2857f93`, but no simulator interaction result is claimed yet.
Tizen x64 tester-package run `51844518585` is packaging and has no emulator UI
result. Older Amazon Automotive run `51834964847` is active with
service-first and parked-setup coverage only. CI run `51839630904` also has
Android JVM/native and Apple jobs in progress. Current-source Android device
interactions, full desktop UI, tvOS, Tizen emulator UI, WebOS, Vega, PS5, and
remaining device/build forms are still open. The goal remains open.

## Previous execution checkpoint — 2026-12-25 19:13 UTC

The QA branch is pushed through `4f8c76cbc`. The tested v3.0.64 app remains
build run `51795405340`, product source
`c57e80ecefd14507e1de4a1290f96530ff67379d`; this work has changed Maestro
flows and tests, not the application source. Playback run `51831552221`
showed media already playing while Maestro skipped its hidden-control semantic
tap. Commit `f1f138210` taps the player center only when Pause is hidden. Fire
TV run `51831552307` showed its TV-specific Settings categories, including
Playback rather than Video Playback. Commit `4f8c76cbc` checks the TV category
set and limits mobile deep Settings checks to touch devices. The Maestro flow
contract suite passed 42 tests after the playback fix and 43 after the TV
settings fix.

Corrected universal Pixel Tablet run `51834759495` and Fire TV run
`51834762695` are queued from `4f8c76cbc`. Fold run `51833538814` remains active
from `8a6d24d6e`, and phone run `51834101724` remains active from `540e840c9`;
both predate the playback fix and are being preserved to completion. The iOS
run `51831047511` is active from older harness `2bc352453`, still building its
simulator app. aerynOS native qualification `51834342701` is active against the
same verified release bytes and the successful matching candidate stage
`51834029014` at `540e840c9`; the tooling gate required dispatch before later
QA-only commits.

Earlier corrected-selector failures remain evidence, not passing results:
`51831552102` Fold, `51831552221` Pixel Tablet, `51831552307` Fire TV, and
`51832001493` phone. Their logs, screenshots, and hierarchies remain under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/ci/`. No app defect
has yet been confirmed from the Settings or playback findings; both fixes are
in the interactive harness and must pass the new emulator runs.

The goal remains open.

## Previous execution checkpoint — 2026-12-25 19:53 UTC

The QA branch is pushed through `39a366d15`. The existing v3.0.64 app is
release run `51795405340`, product source
`c57e80ecefd14507e1de4a1290f96530ff67379d`. Fold run `51835766400`, universal
Pixel Tablet run `51834759495`, and phone run `51834101724` all reached the
profile flow and then failed after profile activation: Android exposed the
profile switcher as an unlabeled child and merged “Discover” plus “Profiles”
into a full-screen clickable semantic node. This is a confirmed app
accessibility defect. Commit `cb2857f93` adds a container boundary around the
profile button and widget coverage for its accessible label, tap action, and
button-sized bounds. The focused Flutter test and Dart formatting check passed.
The nonpublishing public build `51838896390` is now building from that exact
QA commit across the release target matrix so later emulators can install the
fixed app.

The current Android 15 Fold failure `51835766400` also confirms the playback
and Android Back flows pass; the profile/settings flow is the only failing
flow. Its logs and full Maestro diagnostics are retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/ci/51835766400-failed-evidence/`.
Phone `51834101724` and tablet `51834759495` profile evidence is retained in
their corresponding `*-failed-evidence` directories.

Fire TV run `51834762695` reached the logout menu but its selector did not
match the merged accessible row “Account\nSettings”. Commit `39a366d15` makes
the menu anchor accept that visible label; all 45 focused Maestro runner tests
passed. A new Fire TV run using the fixed app and flow is still needed.
Amazon Fire Tablet run `51834961150` failed during fresh-install choices with
an Android ANR after a 5-second focus-event timeout and an 11-second frame;
system logs also show Bluetooth service churn and sustained skipped frames.
The root cause is unresolved; keep this lane open and retry it on the same
emulator class. Failure logs, screenshots, and hierarchies are retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/ci/51834961150-failed-evidence/`.

aerynOS qualification `51837020120` failed because the Settings shortcut
opened the right page and the harness then clicked the same Settings gear,
returning Home before screenshot OCR. Commit `7131b4ce3` removes the second
click; its 31 focused qualification tests passed. Exact tooling stage
`51839113098` passed from `39a366d15`, and qualification `51839301811` is
active against the same release bytes. The failed run evidence is under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/ci/51837020120-failed-evidence/`.

Desktop workspace views passed Linux x64/arm64, Windows x64/arm64, and macOS
x64 in `51835071225`; its macOS ARM64 job was cancelled before steps ran. The
single-lane macOS ARM64 rerun `51839158855` is queued. iOS/iPadOS run
`51831047511` is still building its simulator app from older QA tooling, and
Amazon Automotive run `51834964847` is still active with parked media-host
coverage only. The Android API 28 pass `51819035838` and universal Automotive
pass `51826611576` remain scoped to their recorded smoke/setup flows; neither
counts as full app interaction coverage. Tizen device UI, tvOS, webOS, Vega,
PS5, full desktop UI, and every remaining device form are still open. The goal
remains open.

## Previous execution checkpoint — 2026-12-25 18:53 UTC

The QA branch is pushed through `4eb45d5cd`; the verified v3.0.64 app remains
build run `51795405340`, product source
`c57e80ecefd14507e1de4a1290f96530ff67379d`. The pushed product-independent
fix `aa0a9ab04` matches the observed `Profiles` control and verifies the
server-backed Home content on TV. Its Maestro contract suite passed 42 tests.
The pushed aerynOS harness fix `4eb45d5cd` explicitly activates Settings
before verifying the visible Video Playback category; its focused suite passed
31 tests.

The first Android 15 reruns failed at those mismatches, with screenshots and
hierarchies retained in the task CI scratch. Fold `51829070143`, universal
Pixel Tablet `51829082356`, and Fire TV `51829085475` used old harness
`e7ddc15ee`: the first two expose the profile control as `Profiles`, and Fire
TV shows its Home content without a Home text node. Phone `51829908876` also
failed at the old profile selector after its emulator started with a missing
system-image `devices.xml` warning. The corrected Fold, tablet, and Fire TV
runs `51831552102`, `51831552221`, and `51831552307` are active from
`aa0a9ab04`; corrected phone run `51832001493` is active from `4eb45d5cd`.

aerynOS run `51830399220` showed the installed app still on Home while AT-SPI
found an inactive Settings page, so the native harness mistook hidden content
for the active route. Candidate stage `51832001425` succeeded from
`4eb45d5cd`; qualification `51832244119` is active against the same verified
Linux x64 release bytes. iOS run `51831047511` remains queued on hosted macOS
26 and was dispatched from earlier tooling `2bc352453`; its interaction result
is not claimed.

Earlier release APK API 28 run `51819035838` passed its smoke and playback
journey. Universal Android Automotive `51826611576` passed its service-first
media-host and parked-setup checks; this does not qualify the full vehicle UI.
The native workspace-view probe passed on Linux x64 `51823143440`, Linux ARM64
`51823143201`, Windows x64 `51823143406`, Windows ARM64 `51823143731`, and
macOS x64 `51823431173`. These isolated probes cover rendering, semantics, and
multi-view lifetimes only, not full Pleazyng desktop interaction. Fire Tablet
ARM64, Amazon Automotive ARM64, iOS/iPadOS, macOS ARM64, tvOS, Tizen device UI,
webOS, Vega, and PS5 remain open. The goal remains open.

The goal remains open.

## Latest execution checkpoint — 2026-12-25 17:27 UTC

The first corrected Android 15 runs exposed two more Maestro harness issues.
Fold `51819729103`, phone `51819729015` and universal Pixel Tablet
`51819728876` all passed fresh install, onboarding, library browse, search,
playback and downloads, then failed after Settings → Video Playback returned
to the Settings root. `Manage Libraries` was below the visible viewport and
the flow asserted it without scrolling. The retained Fold screenshot and
hierarchy show that state in
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/ci/51819729103-fold-failure/`.
The shared deep-settings flow now scrolls to that row before asserting it.

Fire TV `51819729007` passed fresh install, onboarding, browse, search,
playback and downloads, then reached the new-profile form with `E2E Guest`
entered. Its accessibility hierarchy exposes the button text twice on
separate lines (`Create profile\\nCreate profile`), although the screenshot
renders one label. The TV selector now accepts that actual semantics string.
Evidence is retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/ci/51819729007-firetv-failure/`.

The same released Android app artifact remains the one from `51795405340`;
these failures came from interaction-test navigation/selectors, not a
confirmed app defect. Rerun Fold, phone, Pixel Tablet and Fire TV against the
next pushed QA harness revision before claiming those lanes.

The first aerynOS rerun `51820879466` stopped at its producer provenance gate
before guest launch because the staged candidate named the prior tooling
commit. Restaging the same Linux x64 bytes from `51795405340` on the then-current
QA head succeeded in `51821416418`; another stage is required after this
checkpoint so its tooling SHA matches the newly pushed tests.

| Lane | Current result | Evidence and limits |
| --- | --- | --- |
| Android Fold, phone and universal Pixel Tablet | `51819729103`, `51819729015` and `51819728876` failed at the same offscreen Manage Libraries assertion. | Primary flows passed through downloads; retry the shared scroll fix. |
| Fire TV | `51819729007` failed to match the duplicated Create profile semantics. | New-profile form screenshot confirms visible app action; retry newline-tolerant selector. |
| Android API 28 | `51819035838` remains active. | Legacy playback only. |
| iOS/iPadOS | `51816267500` remains in its older-source simulator app build. | Full iPhone/iPad flow result is pending. |
| aerynOS | Candidate stage `51821416418` passed; corrected native flow is not yet rerun. | Source artifact remains `51795405340`; no app rebuild is needed. |
| Android Automotive universal | Passed in `51815660566`. | Amazon Automotive remains open. |
| Other targets | Fire Tablet, Amazon Automotive, Linux ARM64, Windows, macOS, tvOS, Tizen, webOS, Vega and PS5 remain open. | Build/package evidence is separate from interaction qualification. |

The goal remains open.

## Latest execution checkpoint — 2026-12-25 17:18 UTC

The aerynOS native interactive run
[`51818928213`](https://github.com/snapetech-org/pleazyng/actions/runs/51818928213)
failed in the QA harness before the Dolby Vision playback checks. Its retained
`keyboard-field.png` shows the app still on the top-level Settings page: the
test had mistaken the visible Search card for the search input and never opened
the search route. On that card, OCR split “Search” and “Settings” across
separate lines, so the native field locator correctly refused to guess.
Evidence is saved under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/ci/51818928213-aerynos-failure-artifacts/`.

The aerynOS harness now activates the visible Search card, types the Dolby
Vision query in its actual search field, and activates the visible Video
Playback result. When a focused search field repeats its label in the page
title, its locator selects the lower field label. This is a harness navigation
fix; the run did not establish an app defect or pass the playback qualification.
The candidate stage passed in
[`51818713199`](https://github.com/snapetech-org/pleazyng/actions/runs/51818713199);
native qualification must be rerun after this correction.

The verified release artifact remains build run `51795405340`, product source
`c57e80ecefd14507e1de4a1290f96530ff67379d`. Current Fold, phone, universal
Pixel Tablet and Fire TV runs `51819729103`, `51819729015`, `51819728876` and
`51819729007` remain active with corrected Maestro selectors. Android API 28
run `51819035838` and iOS source build/simulator run `51816267500` also remain
active. No result is claimed for any active lane.

| Lane | Current result | Evidence and limits |
| --- | --- | --- |
| Android Automotive universal | Passed in `51815660566` using the verified release APK. | Service-first media host and parked setup; Amazon Automotive remains open. |
| Android Fold, phone, universal Pixel Tablet and Fire TV | Runs `51819729103`, `51819729015`, `51819728876` and `51819729007` are active. | Exact release APK from `51795405340`; full interaction results are pending. |
| Android API 28 | Run `51819035838` is active. | Legacy playback journey only; Android 15 flows are separate. |
| iOS/iPadOS | Run `51816267500` is building and testing its simulator app from older QA source. | No iPhone or iPad result is claimed; corrected-source qualification may be needed. |
| aerynOS | Stage passed; native run `51818928213` failed in harness navigation. | Retain its failure evidence and rerun after the current selector fix is pushed. |
| Other targets | Fire Tablet, Amazon Automotive, Linux ARM64, Windows, macOS, tvOS, Tizen, webOS, Vega and PS5 remain open. | Build/package evidence does not count as interactive qualification. |

The goal remains open.

## Latest execution checkpoint — 2026-12-25 17:12 UTC

The QA branch includes focused Maestro and aerynOS harness fixes through
`8a0f481f59952a429e0b4401dee9fe74ca7a9890`. The verified release app artifact
is still from build run `51795405340`, source
`c57e80ecefd14507e1de4a1290f96530ff67379d`; no application files changed
between that source and this checkpoint.

The initial Fold, phone and universal Pixel Tablet flows in
[`51815588538`](https://github.com/snapetech-org/pleazyng/actions/runs/51815588538),
[`51815632325`](https://github.com/snapetech-org/pleazyng/actions/runs/51815632325)
and
[`51815641758`](https://github.com/snapetech-org/pleazyng/actions/runs/51815641758)
passed authentication, onboarding, library browse, search, playback and
downloads, then failed because the profile flow still tapped the old `M`
avatar. Captured hierarchy showed the current `Profiles` control. The Maestro
selectors were corrected across profile, settings, logout and localized
settings flows.

Fire TV run
[`51815651086`](https://github.com/snapetech-org/pleazyng/actions/runs/51815651086)
reached the new-profile form. Its two D-pad presses activated Cancel and opened
the form's expected discard confirmation. The profile submission flow now taps
the visible `Create profile` action; other TV flows continue to exercise remote
navigation. The failed screenshot, hierarchy and Maestro command history are
retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/ci/51815651086-firetv/artifact-download/`.

aerynOS run
[`51815147880`](https://github.com/snapetech-org/pleazyng/actions/runs/51815147880)
timed out waiting for the experimental Dolby Vision row while its settings
search field remained empty. The app preference defaults on and the Linux
default video backend is mpv, so the row is expected. Existing QA code already
documents that AT-SPI `set_text_contents` can report success without updating
Flutter's controller. The harness now clicks the observed field, types through
the emulated keyboard and verifies the entered query. A corrected candidate
stage passed in
[`51818713199`](https://github.com/snapetech-org/pleazyng/actions/runs/51818713199);
native qualification is running in
[`51818928213`](https://github.com/snapetech-org/pleazyng/actions/runs/51818928213).

Four intermediate Android reruns on older immutable QA source
`0c59d7cef61f8de3fd44de40b0edcaaaa97b968d` were canceled before their
interaction suites because the TV submission and Turkish profile selectors
were not yet corrected. No app defect has been confirmed in these runs.

| Lane | Current result | Evidence and limits |
| --- | --- | --- |
| Android Automotive universal | Passed in `51815660566` using the verified release APK. | Covers the service-first media host and parked-account setup; Amazon Automotive remains open. |
| Android Fold, phone, universal Pixel Tablet and Fire TV | Fresh hosted runs `51819729103`, `51819729015`, `51819728876` and `51819729007` are active on the corrected QA revision. | Each uses the exact release APK from `51795405340`; full interaction results are pending. |
| Android API 28 | Run `51819035838` is active. | Covers the legacy playback journey; the broader Android 15 flows do not run on API 28. |
| iOS/iPadOS | Run `51816267500` is still building its simulator app from earlier QA source `cc2558efd31f49eaca1d5760c68a09847d587d95`. | No iPhone or iPad result is claimed; a corrected-source run may be needed after this one completes. |
| aerynOS | Candidate stage passed; native install and interactive qualification is active in `51818928213`. | Uses the Linux x64 release artifact from `51795405340`; updated settings search is not yet verified. |
| Other targets | Fire Tablet, Amazon Automotive, Linux ARM64, Windows, macOS, tvOS, Tizen, webOS, Vega and PS5 remain open. | Build/package evidence does not count as interactive qualification. |

The goal remains open.

## Latest execution checkpoint — 2026-12-25 16:42 UTC

The QA branch is pushed through `cc2558efd31f49eaca1d5760c68a09847d587d95`.
The successful artifact-only build `51795405340` supplies the app from source
`c57e80ecefd14507e1de4a1290f96530ff67379d`; the application files match the
current QA branch. The broad emulator workflow was canceled before any
interaction because hosted macOS ARM64 jobs were not acquired. Independent
runner-class lanes are now running against that verified build artifact.

The universal Android Automotive lane passed in
[`51815660566`](https://github.com/snapetech-org/pleazyng/actions/runs/51815660566).
It installed the verified Automotive APK on the hosted x86_64 Automotive
emulator and passed the service-first media-host and parked-account setup
interactions. Screenshots, UI hierarchy dumps, a qualification receipt and the
emulator log are retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/ci/51815660566-automotive-universal/evidence/`.

Fold, Android phone, Pixel Tablet and Fire TV release-artifact runs are active
in `51815588538`, `51815632325`, `51815641758` and `51815651086`. The iOS
source-build and simulator run `51816267500` is queued. Native aerynOS install
and playback run `51815147880` is still running. Fire Tablet, Amazon Automotive,
Android API 28 and the other desktop and TV lanes remain open.

| Lane | Current result | Evidence and limits |
| --- | --- | --- |
| Android Automotive universal | Passed emulator interaction in `51815660566` using the verified Automotive artifact from build run `51795405340`. | Covers service-first media host and parked-account setup; the Amazon Automotive variant still needs a separate run. |
| Android Fold, phone, Pixel Tablet and Fire TV | Running in `51815588538`, `51815632325`, `51815641758` and `51815651086`. | No interaction result is claimed until the full flow suites finish. |
| iOS/iPadOS | iOS app package build passed in `51795405340`; current-source simulator run `51816267500` is queued. | iPhone and iPad interactions remain unqualified. |
| aerynOS | Native install and playback qualification is running in `51815147880`. | No result is claimed until the hosted VM run finishes. |
| Other targets | Android Fire Tablet, Amazon Automotive, API 28, Windows, macOS, Linux, tvOS, Tizen, webOS, Vega and PS5 remain open. | Package evidence does not qualify their user interactions. |

The goal remains open.

## Latest execution checkpoint — 2026-12-25 16:20 UTC

The QA branch is pushed through `f4ab5efdc1a764e5e755ecbdf2df63a18a99b64f`.
The artifact-only v3.0.64 build run
[`51795405340`](https://github.com/snapetech-org/pleazyng/actions/runs/51795405340)
completed successfully, including the universal macOS DMG. The build used
product source `c57e80ecefd14507e1de4a1290f96530ff67379d`; application files
have not changed between that source and the QA branch head.

An exact-source device interaction run
[`51813236450`](https://github.com/snapetech-org/pleazyng/actions/runs/51813236450)
was canceled at QA source `f4ab5efdc1a764e5e755ecbdf2df63a18a99b64f` after
three queued macOS ARM64 jobs failed runner acquisition: the iOS source build,
Fire Tablet and Amazon Automotive. Their annotations record hosted capacity
constraints. The remaining jobs were canceled before their APK build steps
finished, so no interaction flow ran and no platform pass is claimed. The
legacy Android API 28 and iOS Podfile-lock lanes were not part of that run.

The full CI run
[`51810586810`](https://github.com/snapetech-org/pleazyng/actions/runs/51810586810)
was canceled on the same QA source after its iOS native reliability job was
canceled before acquiring a hosted runner after multiple attempts. The check
annotation records a hosted capacity failure, and the macOS native reliability
job was still queued. The aggregate `Unit Tests` gate failed because the
Flutter shards were canceled with the run; its log records the browser and
extra unit suites as successful and the shard result as `cancelled`. No
individual Flutter test failure was reported before cancellation. This does not
qualify the iOS or macOS native reliability lanes.

The aerynOS stage workflow
[`51814434386`](https://github.com/snapetech-org/pleazyng/actions/runs/51814434386)
passed on the current QA tooling revision, staging the verified Linux x64
artifact from build run `51795405340`. Native install and playback
qualification is in progress in
[`51815147880`](https://github.com/snapetech-org/pleazyng/actions/runs/51815147880).

| Lane | Current result | Evidence and limits |
| --- | --- | --- |
| Android release forms | Play, developer, Automotive, Fire TV and tablet builds and packages passed in `51795405340`. | Run `51813236450` ended before any interactive flow because of hosted runner capacity. Device lanes will be split and use the verified product artifact from `51795405340`; API 28 remains separate. |
| Linux x64/arm64 | Compile, portable, distro, Flatpak and Snap package jobs passed in `51795405340`. | Package evidence; Linux desktop interaction coverage is incomplete. |
| Windows x64/arm64 | Compile, installer, portable and Chocolatey package jobs passed in `51795405340`. | Package evidence; native full-app interaction coverage is incomplete. |
| macOS universal | Universal build and DMG packaging passed in `51795405340`. | Package evidence only; native app interactions are not qualified. |
| iOS/iPadOS | iOS app build passed in `51795405340`. | Simulator interaction did not start: hosted macOS runner acquisition failed in `51813236450`; native iOS reliability was canceled before runner acquisition in `51810586810`. |
| tvOS | ARM64 developer package passed in `51795405340`. | Does not qualify tvOS launch or remote interaction. |
| Samsung Tizen ARM/x64 | ARM validation and x64 emulator-candidate package checks passed in their recorded runs. | Package checks only; no Tizen emulator UI or physical TV interaction is qualified. |
| Amazon Vega and PS5 | Package jobs passed in `51795405340`. | Package evidence only; platform UI interaction is not covered. |
| webOS | Skipped in `51795405340` because current runner selection did not expose a lane meeting the 60 GiB temporary-storage requirement. | No webOS package was produced. Recheck only when compatible capacity is available. |
| aerynOS | The exact-current-revision stage passed in `51814434386`. | Native install and playback qualification is in progress in `51815147880`. |

The goal remains open. Package success is recorded separately from actual app
interaction, and physical device or vendor service gaps remain explicit.

## Latest execution checkpoint — 2026-12-25 15:18 UTC

The QA branch is pushed through `25995cdb62b4426a87f2bd58a97b7662e30b51f6`.
All changes since the platform build source `c57e80ecefd14507e1de4a1290f96530ff67379d`
are CI, workflow-test or Maestro-harness changes; the product files used by
that build match the current QA source. The v3.0.64 build is an artifact-only
QA build on this branch; release publication remains on `main`.

| Lane | Current result | Evidence and limits |
| --- | --- | --- |
| Android release forms | Play, developer, Automotive, Fire TV and tablet package jobs passed in build run [`51795405340`](https://github.com/snapetech-org/pleazyng/actions/runs/51795405340). | Build/package evidence only; current-source emulator walkthroughs have not run yet. |
| Linux x64/arm64 | Compile, portable, distro, Flatpak and Snap package jobs passed in run `51795405340`. | Package evidence; does not qualify full desktop UI or media output on either architecture. |
| Windows x64/arm64 | Compile, Windows package and Chocolatey jobs passed in run `51795405340`. | Package evidence; native full-app interaction remains open. |
| macOS universal and iOS simulator app | Still building in run `51795405340`, with no failed jobs at this checkpoint. | No final Apple build result or simulator interaction result yet. |
| tvOS | ARM64 developer package passed in run `51795405340`. | Does not qualify tvOS app launch or remote interaction. |
| Samsung Tizen ARM | ARM tester TPK run [`51799738390`](https://github.com/snapetech-org/pleazyng/actions/runs/51799738390) passed. The separate ARM build/validation lane in `51795405340` also passed. | Package and structural validation only; no Tizen emulator launch or physical TV is qualified. |
| Samsung Tizen x64 | Package run [`51804990491`](https://github.com/snapetech-org/pleazyng/actions/runs/51804990491) passed host validation and was building native dependencies. | Intended as an emulator package; package and emulator UI remain pending. |
| Amazon Vega and PS5 | Package jobs passed in build run `51795405340`. | Package evidence only; platform UI interaction is not covered by those jobs. |
| webOS | Skipped by build run `51795405340`; the fresh runner selection did not expose a webOS-capable lane meeting its 60 GiB temporary-storage preflight. | No package was produced; a compatible fresh lane is required. |
| Fire TV and profile flow syntax | Old-source Maestro parser failures exposed `pressKey: DOWN`. Commit `c8bc06851` corrected the key syntax. | The current-source full device matrix is still pending. |
| Full Flutter CI | Run [`51801008076`](https://github.com/snapetech-org/pleazyng/actions/runs/51801008076), source `dc22bb65e`, failed one Steam tunnel test after 4,633 passes and 22 skips. The required failure cancelled the rest of the run. | `steam_internet_tunnel_test.dart` timed out with an unhelpful route-settle message; this is not classified as transient yet. Diagnostics were added in `fdf534fb2`. |
| Steam tunnel regression retest | Focused run [`51804071425`](https://github.com/snapetech-org/pleazyng/actions/runs/51804071425), source `fdf534fb`, passed `steam-transport`; `android-engine` was still compiling its pinned native engines. | Flutter test result and route-stage diagnostics are pending. A clean retest is required before dispatching fresh full CI. |
| iOS Podfile lock qualification | Workflow fix `25995cdb6` stopped requiring an unchanged lockfile to appear in the changed-path list. Focused workflow/security tests passed. | Corrected hosted validation run [`51804547270`](https://github.com/snapetech-org/pleazyng/actions/runs/51804547270) is queued. |

The source-revision corrections above are QA harness/workflow fixes; no
application defect has been confirmed in this checkpoint. The Android
interaction workflow must use its current source for Maestro while consuming
the verified `android-apk` from the completed build run. Physical Apple, TV,
vehicle and vendor hardware remain distinct from hosted simulator/emulator
evidence. The goal remains open.

## Latest execution checkpoint — 2026-12-24 04:52 UTC

The QA branch `qa/headless-build-qualification-20261218` is pushed through
`b515672caec5ecfe27a16912162f8a029dce0724`. This source fixes duplicate
metadata-language display names by adding the language code to duplicate
labels. The new widget regression test and all six existing tests in the
focused settings suite passed, and the full repository commit hook passed.
The exact-source Linux x64 debug app was also launched under task-owned Xvfb
`:225` and continued through Settings → General: duplicate Akan options were
shown as `Akan · ak` and `Akan · tw`; each was selected in turn, then the
default was restored. Startup Section was changed to Libraries, reopened to
confirm persistence, and restored to Home. Legacy link converter Preview
returned the expected invalid-input and unsupported-route messages; nothing
opened. The app log has no unhandled Flutter errors.

The deterministic bundle-tree SHA-256 is
`7dbc7a633a8594756b4cd27df989aca28a0964c5f963f81207e53497a9a0be4e`
(1,008 files). Screenshots are under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-open-media-fix-314570117/app-exact-b515672ca/`:
`metadata-language-search.png`, `metadata-language-ak-selected.png`,
`metadata-language-tw-selected.png`, `metadata-language-restored.png`,
`startup-libraries-confirm.png`, `general-settings-home-restored.png`,
`legacy-link-empty-preview.png`, and `legacy-link-invalid-preview.png`.
The sanitized runtime log is
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-open-media-fix-314570117/app-exact-b515672ca.log`.
This qualifies these Settings interactions on Linux x64 debug only; it does
not qualify other platforms, release builds, or the remaining application
surfaces.

The Fire TV and iOS/iPadOS runs remain active on source
`450513b0ef63416e85cff7b5c57006209b143fe2`; they do not requalify source
`b515672caec5ecfe27a16912162f8a029dce0724`.

| Lane | Current result | Evidence and limits |
| --- | --- | --- |
| Linux desktop x64, debug build | Exact-source `b515672ca` Settings walkthrough passed the exercised metadata-language, startup-section, and legacy-link-preview interactions. The earlier Wi-Fi screen-exit check was performed on source `bb7d6fa575545e773c774ff8c6f4fa9a99db28e5`. | Bundle-tree SHA-256 `7dbc7a633a8594756b4cd27df989aca28a0964c5f963f81207e53497a9a0be4e`. Both source runs' screenshots and logs are under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-open-media-fix-314570117/`. These are targeted interactions, not complete Linux UI, Linux ARM64, release packaging, or native audio/video qualification. |
| Amazon Fire TV x86_64 emulator | Corrected exact-source interaction run is in progress. | Run [`51507052718`](https://github.com/snapetech-org/pleazyng/actions/runs/51507052718), source `450513b0ef63416e85cff7b5c57006209b143fe2`, release APK producer `50372806088`. Emulator interaction has not completed. |
| iOS/iPadOS simulator | Exact-source simulator app build is in progress. | Run [`51507152262`](https://github.com/snapetech-org/pleazyng/actions/runs/51507152262), source `450513b0ef63416e85cff7b5c57006209b143fe2`, release run `50372806088`. No simulator interaction result is claimed. |

The goal remains open. Windows and macOS full UI, Linux ARM64 and release UI,
other Android providers and layouts, current-source Fire TV and iOS/iPadOS
flows, tvOS, Tizen, webOS, Vega OS, aerynOS, physical-device classes, and the
remaining feature surfaces still need their own evidence.

## Earlier execution checkpoint — 2026-12-24 04:13 UTC

The QA branch `qa/headless-build-qualification-20261218` is pushed through
`450513b0ef63416e85cff7b5c57006209b143fe2`. This commit corrects the Fire TV
playback flow for hidden Android TV chrome: after the title and loading state
leave, it uses remote Select to reveal controls before checking Pause, and
checks TV Back as a hide-then-exit sequence. The source flow-contract suite
passed all 32 tests, and the full repository commit hook passed. Exact-source
Fire TV and iOS simulator reruns are active.

| Lane | Current result | Evidence and limits |
| --- | --- | --- |
| Linux desktop x64, debug build | The exact patched app from source `bb7d6fa575545e773c774ff8c6f4fa9a99db28e5` was rebuilt and launched on task-owned Xvfb `:225`. After opening Send files over Wi-Fi, opening the transfer screen and returning to Open media reproduced the former no-server disposal path without an unhandled exception. No transfer listener remained. | Bundle SHA-256 `412bc2dcd7f29272c1a59d98835025ba3976b3a2df96f4a00c2326805e8f0954`. Exit screenshot and sanitized startup/runtime log are under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-open-media-fix-314570117/` (`app-fixed-wifi-exit.png`, `app-fixed-bb7d6fa57.log`). `ss` showed only the loopback Dart VM service on port 34539, not a transfer server. This verifies the fixed screen-exit lifecycle on Linux x64 debug only; transfer upload, Linux ARM64, release packaging, and native audio/video remain unqualified. |
| Amazon Fire TV x86_64 emulator | Prior run reached active video playback but failed the shared flow’s Pause visibility check while TV chrome was hidden. | Run [`51496276829`](https://github.com/snapetech-org/pleazyng/actions/runs/51496276829), flow source `0973d7f46b02370cdf87d6722f69777419c9498c`, release APK producer `50372806088`. Browse and search passed. The failure screenshot and accessibility hierarchy show a video surface with no player chrome; retained Android logcat shows the Pleazyng media session in `PLAYING` state at 53.75 seconds. Existing TV player-key coverage documents that TV controls start hidden. This is a confirmed flow expectation defect, not evidence of failed playback. The corrected exact-source rerun is run [`51507052718`](https://github.com/snapetech-org/pleazyng/actions/runs/51507052718), source `450513b0ef63416e85cff7b5c57006209b143fe2`; it is in progress. Failure evidence is retained at `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/remote/run-51496276829-firetv-evidence/`. |
| iOS/iPadOS simulator | Exact-source iOS lane is in progress. | Run [`51507152262`](https://github.com/snapetech-org/pleazyng/actions/runs/51507152262), source `450513b0ef63416e85cff7b5c57006209b143fe2`, release run `50372806088`. No simulator result is claimed until the run finishes. Physical Apple devices, signing, and tvOS remain separate. |
| Android Pixel Fold x86_64 emulator | Interactive run passed on its recorded source. | Run [`51484488347`](https://github.com/snapetech-org/pleazyng/actions/runs/51484488347), source `84e75fef1e5a5450d514b088f21d39fca23142b9`, release run `50372806088`. This is emulator evidence for that exact source and device class; it does not qualify other Android layouts or physical devices. |
| Universal Android Pixel Tablet x86_64 emulator | Interactive lane passed on its recorded source. | Run [`51455523376`](https://github.com/snapetech-org/pleazyng/actions/runs/51455523376), source `2597fffbc95d7357189777452b8baf3428a78e11`, release run `50372806088`. This does not qualify Fire Tablet ARM64. |
| Amazon Fire Tablet ARM64 emulator | Emulator did not reach app interaction. | Run [`51468399191`](https://github.com/snapetech-org/pleazyng/actions/runs/51468399191), source `e5b31d0cf242bbddf8b1a3586327918d721b4e1d`. Hosted macOS ARM64 ran the Android ARM64 guest with TCG (`kvm is not enabled`) and timed out during boot. Evidence is under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/remote/run-51468399191-fire-tablet-evidence/`. No app pass or failure is claimed. |
| Android Automotive universal x86_64 emulator | Selected interactive lane passed on its recorded source. | Universal child of run [`51464981861`](https://github.com/snapetech-org/pleazyng/actions/runs/51464981861), source `f45e5ce13e943d6e5b294bfd2f016e2eac778cec`. This does not qualify Amazon Automotive ARM64, projection mode, or a physical vehicle. |
| Amazon Automotive ARM64 emulator | Emulator failed before app interaction. | Amazon child of run [`51464981861`](https://github.com/snapetech-org/pleazyng/actions/runs/51464981861). Evidence is under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/remote/run-51464981861-automotive-arm64-evidence/`; it records an `audioserver` SIGABRT and ADB timeouts without a UI dump. No app pass or failure is claimed. |

The goal remains open. Windows and macOS full UI, Linux ARM64 and release UI,
other Android providers and layouts, the corrected Fire TV and iOS/iPadOS
flows, tvOS, Tizen, webOS, Vega OS, aerynOS, and physical-device classes still
need their own evidence.

## Earlier execution checkpoint — 2026-12-24 03:17 UTC

The QA branch `qa/headless-build-qualification-20261218` is pushed through
`0973d7f46b02370cdf87d6722f69777419c9498c`. Commit `0973d7f46` makes the
Fire TV Browse flow wait for loaded fixture content and retry D-pad Up until
the Recommended tab receives focus. Its focused widget test and flow-contract
checks passed; the full repository commit hook passed. The same-source Fire TV
requalification is still building its interaction-test APK.

| Lane | Current result | Evidence and limits |
| --- | --- | --- |
| Linux desktop x64, debug build | Exact product source `314570117d58c8c634eb668cb031cba88613c812` was rebuilt and launched on task-owned Xvfb `:225`. Open media → Stream address and Playlist were clicked through: both Play/Open actions were disabled when empty, enabled after entering a reserved example URL, and disabled again after clearing. Video/Audio and Treat as live controls were toggled and restored. Device files and Saved stream favorites routes were inspected; both file-picker entry points opened and were canceled without selecting user files. | Executable `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-build-worktree-20261223/build/linux/x64/debug/bundle/pleazyng`, SHA-256 `d3911a6a1717157e36b31c7bdf5a09feaf2fa145c5682d58d799f244560425fd`. Screenshots and sanitized-session app log are under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-open-media-fix-314570117/`. This verifies these Open media controls on Linux x64 debug only; no stream or playlist was submitted and no playback occurred. The fresh profile has no secret service, so saved streaming settings and credential-dependent routes remain blocked. This does not qualify Linux ARM64, release packaging, or native video/audio devices. |
| Amazon Fire TV x86_64 emulator | Exact-source interactive rerun is active. | Run [`51496276829`](https://github.com/snapetech-org/pleazyng/actions/runs/51496276829), QA source `0973d7f46b02370cdf87d6722f69777419c9498c`, release APK producer run `50372806088`. At this checkpoint, fixture service setup passed and the same-source interaction-test APK was building; emulator flows had not started. |
| Android Pixel Fold x86_64 emulator | Interactive run passed on its recorded source. | Run [`51484488347`](https://github.com/snapetech-org/pleazyng/actions/runs/51484488347), source `84e75fef1e5a5450d514b088f21d39fca23142b9`, release run `50372806088`. This is emulator evidence for that exact source and device class; it does not qualify other Android layouts or physical devices. |
| Universal Android Pixel Tablet x86_64 emulator | Interactive lane passed on its recorded source. | Run [`51455523376`](https://github.com/snapetech-org/pleazyng/actions/runs/51455523376), source `2597fffbc95d7357189777452b8baf3428a78e11`, release run `50372806088`. This does not qualify Fire Tablet ARM64. |
| Amazon Fire Tablet ARM64 emulator | Emulator did not reach app interaction. | Run [`51468399191`](https://github.com/snapetech-org/pleazyng/actions/runs/51468399191), source `e5b31d0cf242bbddf8b1a3586327918d721b4e1d`. Hosted macOS ARM64 ran the Android ARM64 guest with TCG (`kvm is not enabled`) and timed out during boot. Evidence is under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/remote/run-51468399191-fire-tablet-evidence/`. No app pass or failure is claimed. |
| Android Automotive universal x86_64 emulator | Selected interactive lane passed on its recorded source. | Universal child of run [`51464981861`](https://github.com/snapetech-org/pleazyng/actions/runs/51464981861), source `f45e5ce13e943d6e5b294bfd2f016e2eac778cec`. This does not qualify Amazon Automotive ARM64, projection mode, or a physical vehicle. |
| Amazon Automotive ARM64 emulator | Emulator failed before app interaction. | Amazon child of run [`51464981861`](https://github.com/snapetech-org/pleazyng/actions/runs/51464981861). Evidence is under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/remote/run-51464981861-automotive-arm64-evidence/`; it records an `audioserver` SIGABRT and ADB timeouts without a UI dump. No app pass or failure is claimed. |
| iOS/iPadOS simulator | No current simulator result. | Run [`51490357102`](https://github.com/snapetech-org/pleazyng/actions/runs/51490357102) failed checkout because the abbreviated source SHA was passed. Run [`51494187691`](https://github.com/snapetech-org/pleazyng/actions/runs/51494187691) used full product source `314570117d58c8c634eb668cb031cba88613c812`, but its source-app producer was canceled before emitting steps or an artifact and the simulator job was skipped. Neither run establishes an app or simulator result. The iPad keyboard-dismissal flow correction therefore still needs exact-source requalification. |

The goal remains open. Windows and macOS full UI, Linux ARM64 and release UI,
remaining Android providers/layouts, current-source Fire TV and iOS/iPadOS
flows, tvOS, Tizen, webOS, Vega OS, aerynOS, and physical-device classes still
need their own evidence.

## Latest execution checkpoint — 2026-12-24 02:19 UTC

The QA branch `qa/headless-build-qualification-20261218` is pushed through
`09fcd7dd994b8bda3966a9a3503ddac5e9e2e4b7`. This commit changes the iPadOS
Maestro flow to wait for the Jellyfin server form before optionally dismissing
the keyboard; both flow-contract suites and the full repository commit hook
passed. It is a test-flow correction, not an app-code fix. The exact-source
iOS/iPadOS simulator rerun is queued. Current platform results remain distinct:

| Lane | Current result | Evidence and limits |
| --- | --- | --- |
| Linux desktop x64, debug build | Continued the isolated Xvfb `:225` walkthrough through Podcasts and Files & books. Apple Podcasts public search, subscription, episode list, disconnect cleanup, Podcast Index settings, source-type menu, offline filters, sync-source form, and download-limit dialog were exercised. | Product source `b9f1b12737f526122ba7d258b9f81bb64cdd24e6`; executable SHA-256 `d3911a6a1717157e36b31c7bdf5a09feaf2fa145c5682d58d799f244560425fd`. Screenshots and app log are under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-interactive-x64-20261223/`. The temporary podcast subscription was removed and unsaved settings were canceled. This does not qualify Linux release packaging, ARM64, native Wayland video, or audio devices. |
| iOS and iPadOS simulator | Exact-source run queued with the corrected iPad flow. | Run [`51490357102`](https://github.com/snapetech-org/pleazyng/actions/runs/51490357102), source `09fcd7dd994b8bda3966a9a3503ddac5e9e2e4b7`, release run `50372806088`. On prior source `e5b31d0cf`, iPhone passed; iPadOS stopped before opening the server form when the flow tried to dismiss the keyboard too early. No physical iPhone/iPad, signing, or tvOS qualification is claimed. |
| Amazon Fire TV x86_64 emulator | Exact-source interaction run active. | Run [`51484325787`](https://github.com/snapetech-org/pleazyng/actions/runs/51484325787), source `84e75fef1e5a5450d514b088f21d39fca23142b9`, release run `50372806088`. Fixture-backed service setup passed; emulator interaction had not started at this checkpoint. |
| Android Pixel Fold x86_64 emulator | Exact-source interaction run active. | Run [`51484488347`](https://github.com/snapetech-org/pleazyng/actions/runs/51484488347), source `84e75fef1e5a5450d514b088f21d39fca23142b9`, release run `50372806088`. The same-source interaction APK was still building; no flow result yet. |
| Universal Android Pixel Tablet x86_64 emulator | Interactive lane passed. | Run [`51455523376`](https://github.com/snapetech-org/pleazyng/actions/runs/51455523376), source `2597fffbc95d7357189777452b8baf3428a78e11`, release run `50372806088`. This does not qualify Fire Tablet ARM64. |
| Amazon Fire Tablet ARM64 emulator | Emulator never reached app interaction. | Run [`51468399191`](https://github.com/snapetech-org/pleazyng/actions/runs/51468399191), source `e5b31d0cf242bbddf8b1a3586327918d721b4e1d`. Hosted macOS ARM64 launched the Android ARM64 guest with TCG (`kvm is not enabled`) and it timed out at the configured 45-minute boot limit. The emulator log is retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/remote/run-51468399191-fire-tablet-evidence/`. This is an unqualified device lane, not an app-flow pass or failure. |
| Android Automotive universal x86_64 emulator | Interactive lane passed. | Universal job in run [`51464981861`](https://github.com/snapetech-org/pleazyng/actions/runs/51464981861), source `f45e5ce13e943d6e5b294bfd2f016e2eac778cec`. This does not qualify Amazon Automotive ARM64 or a physical car. |
| Amazon Automotive ARM64 emulator | No app UI evidence; emulator lane failed before interaction. | Amazon job in run [`51464981861`](https://github.com/snapetech-org/pleazyng/actions/runs/51464981861). Retained evidence is under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/remote/run-51464981861-automotive-arm64-evidence/`; it records an `audioserver` SIGABRT and ADB timeouts with no UI dump. The device class is unqualified pending a viable emulator run. |

The goal remains open. Windows and macOS full UI, Linux release and ARM64,
other Android layouts and providers, iOS/iPadOS full flows, tvOS, Tizen, webOS,
Vega OS, aerynOS, physical-device classes, and remaining feature surfaces still
need their own evidence.

## Latest execution checkpoint — 2026-12-24 00:39 UTC

The detached QA worktree is at `9e2c0f75213c66297516920e450437ef3f091747`,
and `git ls-remote` confirms the same tip on
`qa/headless-build-qualification-20261218`. Commit `9e2c0f752` corrects the
shared Maestro playback selector to match Flutter's composite `Play, SD` label
while retaining the Play prefix. The focused flow-contract suite and commit
hook passed. The exact-source Fire TV rerun is active; this test correction is
not a product playback fix.

| Lane | Current result | Evidence and limits |
| --- | --- | --- |
| Linux desktop x64, debug build | Continued screen walkthrough in the isolated Xvfb `:225` profile. Podcasts discovery/search, Apple Podcasts subscription and cleanup, Podcast Index credential settings, RSS/Atom add form, and per-feed policy settings were opened. Download-count and retention choices were inspected; Wi-Fi-only, background refresh, and new-episode switches were toggled and restored in the unsaved dialog. The temporary NPR subscription was disconnected and the empty state returned. | Screenshots are under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-interactive-x64-20261223/diagnostics/`. No credentials or source settings were saved. A disposable loopback feed was rejected by the app's private-network guard; this is expected policy and was not recorded as an app failure. Audio playback, provider credentials, and the remaining feature surfaces are not covered by this slice. This remains Linux x64 debug UI evidence only. |
| Android Automotive universal x86_64 emulator | Universal lane passed exact release-artifact and same-source media/launcher/parked-setup interactions. | Run [`51464981861`](https://github.com/snapetech-org/pleazyng/actions/runs/51464981861), app interaction source `f45e5ce13e943d6e5b294bfd2f016e2eac778cec`, release run `50372806088`. The Amazon Automotive ARM64 child is still in progress. No physical-car or projection-mode qualification is claimed. |
| Android Pixel Fold x86_64 emulator | Release APK posture coverage passed; the same-source full interaction suite is active. | Run [`51464750481`](https://github.com/snapetech-org/pleazyng/actions/runs/51464750481), interaction source `f45e5ce13e943d6e5b294bfd2f016e2eac778cec`. This run predates the `9e2c0f752` shared playback selector correction. |
| Amazon Fire TV x86_64 emulator | Corrected-source interaction-test APK is building; emulator interaction has not started. | Run [`51473328221`](https://github.com/snapetech-org/pleazyng/actions/runs/51473328221), exact source `9e2c0f75213c66297516920e450437ef3f091747`, using release run `50372806088`. The earlier `51463447213` failure showed the visible Play button's composite accessibility label and motivated the selector correction. |
| Amazon Fire Tablet ARM64 emulator | Release APK receipt checks passed; same-source interaction APK build is active. | Run [`51468399191`](https://github.com/snapetech-org/pleazyng/actions/runs/51468399191), source `e5b31d0cf242bbddf8b1a3586327918d721b4e1d`, release run `50372806088`. No tablet interaction result is claimed yet. |
| iOS simulator | Exact-source simulator app build is active; simulator launch and interaction have not run yet. | Run [`51469183426`](https://github.com/snapetech-org/pleazyng/actions/runs/51469183426), source `e5b31d0cf242bbddf8b1a3586327918d721b4e1d`. This does not cover physical iPhone/iPad, signing, or tvOS. |

The overall goal remains open. Windows and macOS full application UI, Linux
release-package and ARM64 UI, the remaining Android layouts and provider flows,
full iOS/iPadOS and tvOS surfaces, Tizen, webOS, Vega OS, aerynOS, and physical
device classes still need separate evidence.

## Latest execution checkpoint — 2026-12-23 23:28 UTC

The QA branch `qa/headless-build-qualification-20261218` is pushed through
`f45e5ce13e943d6e5b294bfd2f016e2eac778cec`; `git ls-remote` confirmed that
remote tip. The Fire TV run below exposed a selector gap in the playback flow:
the TV Home rail showed Search as an icon without its text label, so the phone
and tablet selector could not find it. The dedicated TV search flow had already
passed after exposing the rail with D-pad navigation. Commit `f45e5ce13` adds
that TV navigation and the TV search form to the playback flow, plus a focused
contract test. All 29 Maestro flow-contract tests and the full commit hook
passed. The failure evidence is retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/firetv-failed-evidence-51450374774/`.

| Lane | Current result | Evidence and limits |
| --- | --- | --- |
| Linux desktop x64, debug build | Video Playback advanced controls and motion settings exercised; starting values restored. | Product source `b9f1b12737f526122ba7d258b9f81bb64cdd24e6`; executable SHA-256 `d3911a6a1717157e36b31c7bdf5a09feaf2fa145c5682d58d799f244560425fd`; task-owned Xvfb `:225` with a separate test profile. Exercised MPV/GStreamer selection, hardware decoding, external-player settings, pre-roll selection, buffer size, Dolby Vision and fallback/logging toggles, deinterlacing Off/Video/Film, motion smoothing Off/MPV/Neural with neural presets and power-only behavior, all Motion & clarity presets, all six temporal filters, and interpolation threshold at 0%, 1%, and 10%. Motion and playback values were restored; pre-roll is off. Screenshots are under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-interactive-x64-20261223/diagnostics/`. The export screen and output-format control were inspected, but source-file selection and conversion remain unqualified because the Linux picker uses the host desktop portal. This is debug x64 UI evidence only, not Linux release-package, ARM64, Wayland video playback, file conversion, or hardware playback qualification. |
| Universal Pixel Tablet x86_64 emulator | Exact release APK and same-source interaction APK suite passed. | Run [`51455523376`](https://github.com/snapetech-org/pleazyng/actions/runs/51455523376), source `2597fffbc95d7357189777452b8baf3428a78e11`, using release run `50372806088`. Evidence artifact is downloaded to `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/tablet-evidence-51455523376/`. This qualifies the Pixel Tablet x86_64 emulator lane, not Fire Tablet ARM64, a physical tablet, or all tablet layouts. |
| Amazon Fire TV x86_64 emulator | The prior exact-source suite failed only at the playback flow's direct text tap on the icon-only Search rail; five other flows passed. A corrected-source rerun is active. | Failed run [`51450374774`](https://github.com/snapetech-org/pleazyng/actions/runs/51450374774), source `2597fffbc95d7357189777452b8baf3428a78e11`. Corrected run [`51463447213`](https://github.com/snapetech-org/pleazyng/actions/runs/51463447213) uses source `f45e5ce13e943d6e5b294bfd2f016e2eac778cec`; exact-source APK build and Fire TV interaction suite are in progress. |
| Amazon Fire Tablet ARM64 emulator | Exact-source interactive run is active; no interaction result yet. | Run [`51463570461`](https://github.com/snapetech-org/pleazyng/actions/runs/51463570461), source `f45e5ce13e943d6e5b294bfd2f016e2eac778cec`, release run `50372806088`. |

Windows and macOS full application UI, Linux release-package and ARM64 UI,
Android Fold, Automotive, the remaining iOS/iPadOS and tvOS surfaces, Tizen,
webOS, Vega OS, aerynOS, connected-provider branches, and physical-device
classes remain unqualified. The overall goal remains open.

## Latest execution checkpoint — 2026-12-23 20:20 UTC

The QA branch `qa/headless-build-qualification-20261218` is pushed through
`2ef99b186db4c94b90e79933f37b44740e5fc14d`; `git ls-remote` confirmed the
remote tip. This source contains two focused test-flow corrections. Commit
`43faf3aa4` makes Fire TV search navigation wait for the visible rail label
before selecting Search. Commit `2ef99b186` reopens playback controls using
the semantic “Show playback controls” action after the Maestro OSD timeout;
the app’s default click-on-video preference makes a surface tap play/pause.
Both commits passed the full repository commit hook, and all 28 focused
Maestro flow-contract tests passed. No product playback defect is confirmed.

| Lane | Current result | Evidence and limits |
| --- | --- | --- |
| Linux desktop x64, debug build | Home layout and row-management walkthrough passed. | Product source `f1a4dc7d8`; executable SHA-256 `412bc2dcd7f29272c1a59d98835025ba3976b3a2df96f4a00c2326805e8f0954`; task-owned Xvfb `:224` and an isolated profile. Screenshots are under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-more-settings-x64-20261223/`. No connected libraries were available. Direct video playback did not qualify: Xvfb is X11 and the embedded video plane intentionally requires native Wayland. Existing nested-Wayland probes lack the input/capture protocols required for interactive QA. This is not a pass for Linux playback or release packages. |
| Amazon Fire TV x86_64 emulator | Corrected exact-source full interaction suite is active. | Run [`51429151384`](https://github.com/snapetech-org/pleazyng/actions/runs/51429151384), source `2ef99b186db4c94b90e79933f37b44740e5fc14d`, release run `50372806088`. Earlier run [`51416260050`](https://github.com/snapetech-org/pleazyng/actions/runs/51416260050) passed signed APK checks, install/launch and initial D-pad smoke, then failed the Search flow because one Left press had not exposed the rail label. Screenshot, hierarchy and logcat are retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-51416260050-firetv-evidence/`. |
| Universal Pixel Tablet x86_64 emulator | Corrected exact-source full interaction suite is active. | Run [`51429168218`](https://github.com/snapetech-org/pleazyng/actions/runs/51429168218), source `2ef99b186db4c94b90e79933f37b44740e5fc14d`, release run `50372806088`. Earlier run [`51407929011`](https://github.com/snapetech-org/pleazyng/actions/runs/51407929011) passed release APK interaction and then failed when the flow used a centered surface tap after controls hid. The app defaults that tap to play/pause; this was a test-flow mismatch. The failure screenshot, hierarchy, flow log and logcat are retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-51407929011-tablet-evidence/`. This is not Fire Tablet ARM64 evidence. |
| Android Pixel Fold x86_64 emulator | A pre-fix exact-source suite failed the pending-track flow; corrected-source full rerun is active. | Earlier run [`51407910887`](https://github.com/snapetech-org/pleazyng/actions/runs/51407910887), source `c5d7102e897e7874b5b07506a696921325f3aa19`, passed release APK posture checks and earlier settings flows, then failed after the player controls hid because the regression flow tapped the video surface. That surface tap follows the app’s default play/pause preference. Failure log and artifacts are retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-51407910887-fold-evidence/`. Corrected-source run [`51429854011`](https://github.com/snapetech-org/pleazyng/actions/runs/51429854011) uses source `2ef99b186db4c94b90e79933f37b44740e5fc14d` and is building its exact-source QA APK. |
| Legacy Android API 28 x86_64 emulator | Release APK smoke and exact-source playback flow passed. | Run [`51420857069`](https://github.com/snapetech-org/pleazyng/actions/runs/51420857069), product source `36d47b1b65808cf8d3b8d060ba2c0332bfb6a918`, release run `50372806088`. The run installed the release APK, built and installed a separate exact-source QA APK, and passed the scoped Android 9 x86_64 playback flow. Release APK SHA-256 `a8eeff3b6264202883318ea2017ee6c42ce4beb891613ac628bf0382aa9f2770`; QA APK SHA-256 `a90dc442ffdc4583dc247b3cb05154ed87b672a37a905885f8fa8d1652b10e92`. Qualification receipt and logs are under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-51420857069-android-legacy-evidence/`. This is API 28 playback coverage, not the complete app suite. |
| iOS/iPadOS simulator | Exact-source simulator app build remains active. | Run [`51420750160`](https://github.com/snapetech-org/pleazyng/actions/runs/51420750160), product source `36d47b1b65808cf8d3b8d060ba2c0332bfb6a918`. The simulator UI flow has not started. No physical iPhone or iPad is covered. |
| Android Automotive universal x86_64 emulator | Scoped service-first and parked-setup flows passed for release and same-source APKs. | Run [`51420850839`](https://github.com/snapetech-org/pleazyng/actions/runs/51420850839), product source `36d47b1b65808cf8d3b8d060ba2c0332bfb6a918`. This does not qualify a physical vehicle or Amazon Automotive ARM64. |
| Amazon Fire Tablet ARM64 emulator | No app interaction ran. | Run [`51420836088`](https://github.com/snapetech-org/pleazyng/actions/runs/51420836088) waited 15 minutes without runner assignment and was cancelled with zero steps. This is a hosted-capacity blocker, not an app result. |
| Amazon Automotive ARM64 emulator | No app interaction ran. | Run [`51420843352`](https://github.com/snapetech-org/pleazyng/actions/runs/51420843352) waited 15 minutes without runner assignment and was cancelled with zero steps. This is a hosted-capacity blocker, not an app result. |

Windows/macOS application UI, Linux release-package and ARM64 UI, tvOS,
physical Fire Tablet and vehicle, Tizen UI, webOS, Vega OS, aerynOS,
connected-provider branches and physical-device classes remain unqualified.
The goal remains open.

## Prior checkpoint — 2026-12-23 19:29 UTC

The QA branch `qa/headless-build-qualification-20261218` is pushed through
`36d47b1b65808cf8d3b8d060ba2c0332bfb6a918`; `git ls-remote` confirmed the
remote tip. The Android platform runs below are still active, with no failed
jobs at this checkpoint.

| Lane | Current result | Evidence and limits |
| --- | --- | --- |
| Linux desktop x64, debug build | Home layout reset, row management, custom-row add/edit/delete, hero controls and ordering controls passed. | Product source `f1a4dc7d8`; executable SHA-256 `412bc2dcd7f29272c1a59d98835025ba3976b3a2df96f4a00c2326805e8f0954`; task-owned Xvfb `:224` with an isolated profile. Confirmed the stock hero-layout reset; removed the Next Up row; inspected all four content choices and the collection-specific options; saved a Recently Added custom row with Home, Hero and Auto-slide enabled; edited its title and Auto-slide setting; deleted it through the confirmation dialog; and added `QA Reorder`. Dragging Continue Watching above that row succeeded while reordering was unlocked; the same drag was blocked after locking. The isolated profile now contains `QA Reorder` and Continue Watching, with Next Up and the temporary test row removed. Screenshots are under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-more-settings-x64-20261223/`. No app defect was observed in these flows. No connected libraries were available, so provider-backed row content and library/collection selection remain unqualified. This is Linux x64 debug settings evidence only. |
| Amazon Fire TV x86_64 emulator | Exact-source interaction run is building its QA APK. | Run [`51416260050`](https://github.com/snapetech-org/pleazyng/actions/runs/51416260050), source `c6e058d73c4c90e20850d05dc7694241d6331745`, release run `50372806088`. Fire TV APK signature and build-receipt checks passed; the fixture-backed Jellyfin service passed; the same-source interaction APK build is active. No app interaction result yet. |
| Android Pixel Fold x86_64 emulator | Exact-source interaction coverage is active. | Run [`51407910887`](https://github.com/snapetech-org/pleazyng/actions/runs/51407910887), source `c5d7102e897e7874b5b07506a696921325f3aa19`. Exact release APK extraction, QA APK build and emulator creation passed; release APK posture checks passed; interaction coverage on the same-source QA APK is active. |
| Universal Pixel Tablet x86_64 emulator | Exact-source interaction coverage is active. | Run [`51407929011`](https://github.com/snapetech-org/pleazyng/actions/runs/51407929011), source `c5d7102e897e7874b5b07506a696921325f3aa19`. Exact release APK extraction, QA APK build, emulator creation, and release APK interaction passed; same-source QA APK interaction coverage is active. This is not Fire Tablet ARM64 evidence. |

Windows/macOS application UI, Linux release-package and ARM64 UI, iOS/iPadOS,
tvOS, Fire Tablet ARM64, Automotive ARM64, Tizen UI, webOS, Vega OS, aerynOS,
connected-provider branches, and physical-device classes remain unqualified.
The goal remains open.

## Latest execution checkpoint — 2026-12-23 19:15 UTC

The QA branch `qa/headless-build-qualification-20261218` is pushed through
`c6e058d73c4c90e20850d05dc7694241d6331745`; `git ls-remote` confirmed the
remote tip. The Fire TV search-flow correction is at this source. Its
28 Maestro flow-contract tests and the commit hook passed.

| Lane | Current result | Evidence and limits |
| --- | --- | --- |
| Linux desktop x64, debug build | Interactive Appearance settings walkthrough passed; all changed values were restored. | Product source `f1a4dc7d8`; executable SHA-256 `412bc2dcd7f29272c1a59d98835025ba3976b3a2df96f4a00c2326805e8f0954`; isolated task-owned Xvfb `:224`. Exercised System/Light/Dark/OLED themes, Display Scale 100→120→100, Fit to Screen edge selection and +/- with Reset/Cancel, accessibility text size and four toggles, Grid/List, density extremes, grid spacing, episode poster style, episode/spoiler/watched options, Home hero/backdrop/screensaver options, screensaver delay, Continue Watching size/actions, Home layout manager and hero remote settings, and the Add Home row content picker (cancelled without saving). Final state was verified at the baseline values. Screenshots are under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-more-settings-x64-20261223/`; the app process remains on this task-owned Xvfb. This qualifies those settings routes on Linux x64 debug only, not the full Linux app, release package, or ARM64. The screensaver library chooser reported no connected media libraries, so its provider-backed selection path remains unqualified. |
| Amazon Fire TV x86_64 emulator | Old run failed in the Search flow; corrected-source run is queued. | Run [`51401994919`](https://github.com/snapetech-org/pleazyng/actions/runs/51401994919), source `bcff9b0071156fc17f5459db20760dc7c949d883`, passed signed APK install/launch/remote-input smoke, then failed at “Search media and open a result” step 16. The fixed `Left → Up → Center` sequence ended on Zulu Zone 4 details with Play focused; Search was not opened. Screenshot and hierarchy are under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-51401994919-firetv-evidence/`. Commit `c6e058d73` now waits for Search and follows D-pad focus until Search is focused before activating it. Exact-source run [`51416260050`](https://github.com/snapetech-org/pleazyng/actions/runs/51416260050) uses release run `50372806088` only for signed release smoke and source `c6e058d73c4c90e20850d05dc7694241d6331745` for the interaction APK; it was queued at this checkpoint. A mis-dispatched run [`51416153859`](https://github.com/snapetech-org/pleazyng/actions/runs/51416153859) with an abbreviated source input was cancelled before APK build or app interaction and provides no qualification. |
| Android Pixel Fold x86_64 | Exact-source interaction run is still building its QA APK. | Run [`51407910887`](https://github.com/snapetech-org/pleazyng/actions/runs/51407910887), source `c5d7102e897e7874b5b07506a696921325f3aa19`. The `Show playback controls` semantic helper fix is included; no c5d7102 app interaction result yet. |
| Universal Pixel Tablet x86_64 | Exact-source interaction suite is running. | Run [`51407929011`](https://github.com/snapetech-org/pleazyng/actions/runs/51407929011), source `c5d7102e897e7874b5b07506a696921325f3aa19`, had reached the tablet interaction coverage step. Its earlier same-source APK build and emulator creation completed. No terminal result yet. |

Windows and macOS application UI, Linux release-package and ARM64 UI, iOS/iPadOS and tvOS interaction, Fire Tablet ARM64, Automotive ARM64, Tizen UI, webOS, Vega OS, aerynOS, connected-provider branches, and physical-device classes remain unqualified. The full goal remains open.

## Latest execution checkpoint — 2026-12-23 16:04 UTC

The QA branch `qa/headless-build-qualification-20261218` is pushed through
`c00527811380583115eaa3e6c7211588ce055784`; that remote tip was verified before
this ledger update. The Linux application fix below is from exact product source
`21bd7fa8de688f04d32290523e0c1334db3294ec`; the active Android and Tizen runs
below use exact source `12d7c76d075c910c3c8d5b546d595b651671ea61`. The intervening
`c005278` commit changed this QA record only.

| Lane | Current result | Evidence and limits |
| --- | --- | --- |
| Linux desktop x64, debug build | Podcast policy save and persistence passed after a product fix. | App source `21bd7fa8de688f04d32290523e0c1334db3294ec`; executable SHA-256 `b627317c67e7ee20b558e133f694c3329b6faeb9ff4bb0899968879f6b363c77`. On task-owned Xvfb `:221` with a fresh XDG profile, turned off “Download on Wi-Fi only”, saved, verified the stored `podcast-policy-v1` JSON has `wifiOnly:false`, reopened the policy dialog and verified the switch remained off. Previously this save showed “The source is unavailable” and did not persist. Screenshots and app log are under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-podcast-2101ddadb/`. This covers the Linux x64 debug UI for this settings path only. |
| Linux desktop x64, debug build | Saved-streaming-settings recovery passed against an isolated synthetic-corruption profile. | Same app source and executable digest as above. A copy of the task-owned profile had its encrypted `remote_stream_state` replaced with the malformed test value `enc:v2:{}`. Pleazyng displayed the unreadable-settings warning. Choosing the in-app Clear action returned to the provider settings without that warning; the database then contained one repaired protected payload (`enc:v2:` prefix, 271 characters). Screenshot: `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-streaming-corrupt-test/clear-result.png`; database: `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-streaming-corrupt-test/xdg-data/org.snapetech.pleazyng/publications.sqlite`. This is a synthetic recovery-flow result, not provider-account qualification. |
| Amazon Fire TV x86_64 | Full current-source interaction suite active after a flow assertion correction. | Run [`51368628515`](https://github.com/snapetech-org/pleazyng/actions/runs/51368628515), source `12d7c76`. Old run `51350968016` failed because its UI flow required an `Overview` label absent from the TV detail view. The corrected flow checks the actual synopsis and Play control; its contract tests passed 27/27. The current run has not completed. |
| Android Pixel Fold x86_64 | Full current-source interaction suite active. | Run [`51368661280`](https://github.com/snapetech-org/pleazyng/actions/runs/51368661280), source `12d7c76`. Older run `51350967807` stopped at a logout/home assertion and the collected hierarchy was the Android launcher; exact-source rerun is needed before classifying it as an app defect or pass. |
| Universal Pixel Tablet x86_64 | Full current-source interaction suite active. | Run [`51368668154`](https://github.com/snapetech-org/pleazyng/actions/runs/51368668154), source `12d7c76`. Older run `51350968146` failed a codec sample assertion expecting Play while its captured screen showed active playback/Pause. The current rerun will determine whether the flow issue reproduces. It does not qualify Fire Tablet ARM64. |
| Amazon Fire Tablet ARM64 | Current-source run was cancelled before app steps; no interaction result. | Run [`51368674139`](https://github.com/snapetech-org/pleazyng/actions/runs/51368674139), source `12d7c76`. Its only target job waited about 20 minutes, then was cancelled with zero steps. Treat as a hosted runner queue/capacity outcome, not an app failure or pass. |
| Android Automotive universal x86_64 | Current-source release and same-source app flows passed in the emulator. | Run [`51368679808`](https://github.com/snapetech-org/pleazyng/actions/runs/51368679808), source `12d7c76`. The hosted x86_64 emulator exercised service-first media and parked setup on the release and exact-source APKs. Retained evidence artifact: `automotive-media-interaction-evidence-universal-51368679808`. No physical vehicle or Amazon Automotive ARM64 is covered. |
| Legacy Android API 28 x86_64 | Exact-source interaction suite is still building its interaction APK. | Run [`51368685770`](https://github.com/snapetech-org/pleazyng/actions/runs/51368685770), source `12d7c76`. The emulator playback flow has not started. |
| Public Tizen tester packages, ARM and x64 | Both package jobs passed. | ARM run [`51369275973`](https://github.com/snapetech-org/pleazyng/actions/runs/51369275973) and x64 run [`51369282784`](https://github.com/snapetech-org/pleazyng/actions/runs/51369282784), both source `12d7c76`. Host validation, signed tester-package inspection and retained symbol steps passed. These results do not exercise Tizen UI or establish recipient/store signing. |
| Unsigned iOS/macOS/tvOS compile | No Apple platform compile step ran. | Run [`51368972280`](https://github.com/snapetech-org/pleazyng/actions/runs/51368972280), source `12d7c76`, ended with failure after all three `macos-26` jobs were cancelled with zero steps. This is a queue-capacity outcome, not a compiler result; no platform compile is qualified by it. |
| Amazon Automotive ARM64 | No current-source app interaction run. | Prior run `51323021289` timed out booting its emulator under TCG without KVM before APK install. Preserve that as an execution-capacity blocker; it is neither app pass nor app failure. No compatible approved route has been established. |

Previous-source iOS run [`51350647911`](https://github.com/snapetech-org/pleazyng/actions/runs/51350647911) built the iOS simulator app successfully from source `825d204116c240c46e77d53737351b8dbd3456bc`, but its simulator interaction job was cancelled before any step. The retained app archive is `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/remote/run-51350647911-ios-queued-cancel/ios-compatibility-app/ios-simulator-app.zip` (SHA-256 `321972635f7d986d2a175ba2d614b978b96b1d57f4c285b121cbc5f5b7eed4e6`). It does not qualify iOS UI. A single current-source iOS run remains to be started when the hosted macOS runner has a usable slot.

The goal remains open: Windows/macOS application UI, Linux ARM64 and
release-package UI, iOS/iPadOS interaction, tvOS interaction, Fire Tablet
ARM64, Automotive ARM64, Tizen interaction, webOS, Vega OS, aerynOS, additional
provider paths and physical-device classes remain unqualified.

## Previous execution checkpoint — 2026-12-23 14:29 UTC

QA branch `qa/headless-build-qualification-20261218` is pushed through
`825d204116c240c46e77d53737351b8dbd3456bc`; `git ls-remote` confirmed that
remote tip immediately before this ledger update. The worktree is clean before
the update. Android and iOS runs in this checkpoint use the exact `825d204`
source. The Linux UI bundle was built from `e7b8bc88c`; the only later change
before `825d204` is the Android browse-flow assertion and its contract test.

| Lane | Current result | Evidence and limits |
| --- | --- | --- |
| Linux desktop x64, debug build | Source player and listening controls were exercised in an isolated Xvfb `:221` with Openbox and a fresh XDG profile. | App source `e7b8bc88cc7f2bddfb878b4ebb943a1b540e9b1a`; executable SHA-256 `95209df5d0f99fa4380e8d086b3bdafbfdd55f85514914ca98f81dbdfdd01c16`. The Go to time dialog accepted `0:30` and closed without the disposed-controller assertion; the underlying Science Friday request returned HTTP 502, so live seek and current feed playback could not be verified. Custom speed `1.5×` applied. Sleep timer choices included 5 minutes and custom 2 minutes; both started, and Off stopped them. Bookmark note creation/edit/export/deletion worked; reopening navigated back to the player, but seek could not complete while the source returned HTTP 502. The exported JSON was 693 bytes, format `plezyng-annotations` v1, SHA-256 `6e893ccf6844605af0648a7af91eff05491c243023d3568b297be20666754985`, retained as `podcast-book-notes-qa-20261223.json`. Smart rewind and skip intervals were changed and restored; “Use these listening controls for new books” wrote the baseline `{smartRewind:true, backwardSeconds:15, forwardSeconds:30}` preference. Screenshots and logs are under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-podcast-2101ddadb/`. The save picker opened on the task-owned virtual display after removing inherited host Wayland variables. This is Linux x64 debug UI evidence only; the feed HTTP 502 is external provider evidence, not a product pass or finding. |
| Android Automotive universal x86_64 emulator | Passed against both the selected release APK and an exact-source QA APK. | Run [`51350697523`](https://github.com/snapetech-org/pleazyng/actions/runs/51350697523), exact workflow/source head `825d204116c240c46e77d53737351b8dbd3456bc`. The release APK passed 12 service/launcher checks and parked setup; the source APK passed 11 checks and the same Maestro parked-setup flow. Release APK SHA-256 `53313fac744b6f0f36b752a494d537e3384982796e8c86a27ba34389ac6d6415`; exact-source QA APK SHA-256 `40099116f74233d51acfcf3001f5d11b85128744e3f719fd10c7b8c7b4fd5b9f`. Emulator screenshots, hierarchies, qualification JSON and logs are retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/remote/run-51350697523-automotive-universal-evidence/`. Amazon Automotive ARM64 and physical vehicles remain unqualified. |
| Amazon Fire TV x86_64 | Corrected full exact-source interaction suite is active. | Run [`51350968016`](https://github.com/snapetech-org/pleazyng/actions/runs/51350968016), source `825d204116c240c46e77d53737351b8dbd3456bc`. The interaction APK is building; this is the first run using the corrected visible `Alpha Archive` Browse assertion. |
| Android Pixel Fold x86_64 | Full exact-source interaction suite is active. | Run [`51350967807`](https://github.com/snapetech-org/pleazyng/actions/runs/51350967807), source `825d204116c240c46e77d53737351b8dbd3456bc`. The same-source interaction APK is building; posture smoke and app flows have not yet completed. |
| Universal Pixel Tablet x86_64 | Full exact-source interaction suite is active. | Run [`51350968146`](https://github.com/snapetech-org/pleazyng/actions/runs/51350968146), source `825d204116c240c46e77d53737351b8dbd3456bc`. The same-source interaction APK is building; this is not Fire Tablet ARM64 evidence. |
| Legacy Android API 28 x86_64 | Exact-source API 28 interaction suite is active. | Run [`51350697897`](https://github.com/snapetech-org/pleazyng/actions/runs/51350697897), source `825d204116c240c46e77d53737351b8dbd3456bc`. The interaction APK is building. |
| iOS/iPadOS simulator | Exact-source simulator app and iPhone/iPad interaction lane are active. | Run [`51350647911`](https://github.com/snapetech-org/pleazyng/actions/runs/51350647911), source `825d204116c240c46e77d53737351b8dbd3456bc`. The simulator app build/checkpoint is running; no interaction result yet. This does not qualify signing, physical devices or tvOS. |

Three dispatches (`51350182932`, `51350183723` and `51350183318`) failed before checkout because the source SHA supplied to GitHub was invalid; they are not app results. Correct full-SHA Fire TV, Fold and Tablet runs above are active.

The goal remains open. Full Windows and macOS application interaction, Linux ARM64 and release-package UI, Fire Tablet ARM64, Automotive ARM64, complete iOS/iPadOS coverage, tvOS, Tizen interaction, webOS, Vega OS, aerynOS and physical-device classes are not qualified. The active hosted runs above must finish before recording their results.

## Previous execution checkpoint — 2026-12-23 12:12 UTC

The pushed QA branch was at `f875889465f1fab5981c4af1b2f8f349373c8979` at this checkpoint. Its remote tip was verified with `git ls-remote`; the worktree was clean before the subsequent ledger update. The Linux pass found no product defect, so that checkpoint was evidence-only.

| Lane | Current result | Evidence and limits |
| --- | --- | --- |
| Linux desktop x64, debug build | Additional exact-source General Settings and legacy-link interactions passed under isolated Xvfb `:199`. | App source `784ce2e`; executable SHA-256 `a91d0a49364126fed1c6bed969c62c36f4118cb2ef6dc27802ff814831a68eb2`, rechecked from the executable. Changed interface language from Follow system to French (Canada), verified translated navigation/settings, and restored Follow system. Regional format changed from interface language to Follow system; metadata changed to French and restored to Match interface language. Startup section changed Home → Libraries and restored Home. Start in fullscreen toggled on and off. Force TV mode stayed off because its UI says app restart is required. Legacy link converter pasted and previewed `plezy://play?server=s1&id=i1&profile=Kids%20%26%20Teens` as `pleazyng://play?server=s1&id=i1&profile=Kids%20%26%20Teens`, copied the preview, and rejected `plezy://unknown` with “Nothing was opened.” No media or route was launched. Screenshots are under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-picker-isolated/`, including `general-language-french-ca.png`, `metadata-language-french.png`, `startup-libraries-selected.png`, `fullscreen-enabled.png`, `legacy-link-preview-valid-paste.png` and `legacy-link-unsupported-route.png`. These results are Linux x64 debug evidence only. |
| Universal Pixel Tablet x86_64 | Full exact-source interaction suite remains active at `Run Android interaction coverage on the tablet`. | Run [`51317453491`](https://github.com/snapetech-org/pleazyng/actions/runs/51317453491), QA head `aa28bf18a`, product source `784ce2e`. Prior basic/real-Jellyfin flows passed; codec sheet routing was corrected in `aa28bf18a` and this is its full rerun. |
| iOS/iPadOS simulator | iOS app build passed; iPad simulator authentication and server-choice flow is active. | Run [`51311504567`](https://github.com/snapetech-org/pleazyng/actions/runs/51311504567), QA head `b8245642f`, product source `784ce2e`. Simulator build success is not interaction completion, Apple signing, physical iPhone/iPad, or tvOS qualification. |
| Android Pixel Fold x86_64 | Corrected full suite remains active; current step is building the fixture-backed Jellyfin service. | Run [`51319590425`](https://github.com/snapetech-org/pleazyng/actions/runs/51319590425), QA head `1647df347`, product source `784ce2e`. A focused AV1 pause/resume replay passed earlier, but the prior full suite failure remains open until the complete rerun passes. |
| Amazon Fire TV x86_64 | Same-source full requalification remains active; interaction-test APK is building. | Run [`51321987346`](https://github.com/snapetech-org/pleazyng/actions/runs/51321987346), QA head `f87588946`, product source `784ce2e`. This includes the Browse-focus assertion correction; no result yet. |
| Amazon Automotive ARM64 emulator | No app or interaction steps ran; hosted job was cancelled while queued with zero steps. | Run [`51323021289`](https://github.com/snapetech-org/pleazyng/actions/runs/51323021289). This is a runner admission/capacity outcome, not an app result. API evidence remains under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/remote/run-51323021289-automotive-amazon-evidence/`. The prior Automotive x86_64 emulator pass remains separate and does not qualify ARM64 or a physical vehicle. |

The goal remained open. Linux ARM64/release UI, Windows and macOS full application UI, Fire Tablet ARM64, Automotive ARM64, tvOS, Tizen interaction, webOS, Vega OS, aerynOS and physical-device classes were not qualified. Current hosted runs above had to finish before their results were recorded.

## Previous execution checkpoint — 2026-12-23 11:25 UTC

The Android app under test remains product source `784ce2ef57d75a2a7f1550fb77c7547ddece7fc4`.
QA commit `e26f4ba5a` corrected lane selection, and `b8245642f` corrected
Fire TV shared-suite navigation; `aa28bf18a` corrected codec-sheet routing
after an audio-track reload. Those are QA-only changes; none changes app code.
The latest ledger checkpoint is `1647df347`. A further Fire TV flow correction
is being validated against the same product source.

| Lane | Current result | Evidence and limits |
| --- | --- | --- |
| Linux desktop x64, debug build | Exploratory settings/control sweep exercised under isolated Xvfb `:198`; a separate settings backup flow passed under isolated Xvfb `:199`; earlier library, search, detail, download and offline-detail flows are recorded below. | App source `784ce2e`; executable SHA-256 `a91d0a49364126fed1c6bed96962c36f4118cb2ef6dc27802ff814831a68eb2`. Video Playback settings, playback options, advanced controls, regex editors, subtitle styling and HDR/SDR export options were exercised and restored to their starting values. The earlier file-picker attempt inherited host KDE/Wayland variables and was stopped before interacting with any host portal. A fresh-profile replay used a private D-Bus, `DISPLAY=:199`, `GDK_BACKEND=x11`, `GTK_USE_PORTAL=0`, and no `WAYLAND_DISPLAY`; the native save and open pickers both opened. Export Settings wrote a 135-byte JSON file, then Import Settings selected that file and completed with `0` settings applied and `0` skipped. This qualifies the settings backup picker flow on Linux x64 debug only. Video conversion/input and Linux ARM64 or release-package flows remain unqualified. Evidence: `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-ui-784ce2e/` and `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-picker-isolated/`. |
| Android Pixel Fold x86_64, full suite | Corrected-head full suite is running; earlier full-suite failure remains unresolved while the AV1 pause/resume slice passes. | Run [`51287994284`](https://github.com/snapetech-org/pleazyng/actions/runs/51287994284) used product source `784ce2e`. The Pause tap was logged, but the failure screenshot still showed the Pause icon and Android media-session logs continued reporting `PLAYING`; evidence remains under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/remote/run-51287994284-fold-evidence/`. The exact-source single-flow replay of `.maestro/media_flows/03_av1.yaml` passed as [`51307249954`](https://github.com/snapetech-org/pleazyng/actions/runs/51307249954), but does not establish that the complete Fold suite passes. Full Fold run [`51319590425`](https://github.com/snapetech-org/pleazyng/actions/runs/51319590425) is active on QA head `1647df347` with the same product source. |
| Universal Pixel Tablet x86_64 | Basic and real-Jellyfin flows passed; codec media flow failed at H.264/ASS track selection. | Run [`51286034469`](https://github.com/snapetech-org/pleazyng/actions/runs/51286034469), product source `784ce2e`, first failed at `"A", focused` in `.maestro/regression_flows/03_tv_library_focus.yaml`; this does not establish a touch-navigation defect. QA commit `e26f4ba5a` isolates the TV-remote flow. Rerun [`51299721633`](https://github.com/snapetech-org/pleazyng/actions/runs/51299721633) passed 9/9 basic flows, 2/2 real-Jellyfin flows, and the first three codec samples. The fourth sample failed because the flow could toggle an already-open Audio & Subtitles sheet closed after the selected row disappeared during audio reload. QA commit `aa28bf18a` now checks the exact sheet title before toggling and guards that distinction in the flow contract test. The full exact-source retest [`51317453491`](https://github.com/snapetech-org/pleazyng/actions/runs/51317453491) is active. Failure log and evidence are under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/remote/run-51299721633-tablet-failure.log` and `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/remote/run-51299721633-tablet-evidence/`. |
| Amazon Fire TV x86_64 | Emulator install and D-pad smoke passed; full shared suite found another TV navigation-flow mismatch. | Run [`51311486281`](https://github.com/snapetech-org/pleazyng/actions/runs/51311486281), app source `784ce2e`, booted the Android TV API 36 x86_64 emulator, installed and launched the release APK, and passed remote D-pad smoke. On the same-source Maestro app, onboarding and Android Back flows passed; “Browse library and open media details” failed because the blind D-pad sequence ended on the empty Playlists tab instead of the Browse tab. The flow now asserts that Browse has focus before selecting it; contract tests pass (27/27). This is a QA-only correction, not an app-code finding. Rerun is pending. Failure log and artifacts: `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/remote/run-51311486281-firetv-failure.log` and `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/remote/run-51311486281-firetv-evidence/`. The earlier route mismatch evidence from run [`51299727292`](https://github.com/snapetech-org/pleazyng/actions/runs/51299727292) remains at `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/remote/run-51299727292-firetv-evidence/`. |
| Amazon Fire Tablet ARM64 emulator | Failed before app install or interaction; no UI result. | Run [`51286391718`](https://github.com/snapetech-org/pleazyng/actions/runs/51286391718) spent 45 minutes waiting for the ARM64 Pixel Tablet emulator on hosted macOS and ended with “ARM64 Pixel Tablet emulator failed to boot.” The run also logged a missing `devices.xml`; this is an emulator-capacity/setup blocker, not an app pass or app failure. The downloaded diagnostic artifact is under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/remote/run-51286391718-fire-tablet-evidence/`. |
| Android Automotive x86_64 | Universal Automotive emulator lane passed its selected media/launcher/parked-setup interactions. | Run [`51286089652`](https://github.com/snapetech-org/pleazyng/actions/runs/51286089652). Its Amazon ARM64 lane was cancelled before a result. No physical-vehicle or projection-mode qualification is claimed. |
| Legacy Android API 28 x86_64 | Exact-source interaction lane passed. | Run [`51286391918`](https://github.com/snapetech-org/pleazyng/actions/runs/51286391918); this is API 28 emulator evidence only. |
| iOS simulator | Prior run cancelled before interaction; fresh exact-source simulator qualification is active. | Run [`51286327390`](https://github.com/snapetech-org/pleazyng/actions/runs/51286327390) did not reach the simulator. New run [`51311504567`](https://github.com/snapetech-org/pleazyng/actions/runs/51311504567) is building the iOS app from QA commit `b8245642f`, app source `784ce2e`. |
| Apple compile | macOS compile passed; iOS and tvOS jobs were cancelled before execution. | Run [`51277461618`](https://github.com/snapetech-org/pleazyng/actions/runs/51277461618). Compilation is not UI interaction, signing, or physical-device qualification. |
| Tizen x64 and ARM tester packages | Host validation and package jobs passed. | Runs [`51287821290`](https://github.com/snapetech-org/pleazyng/actions/runs/51287821290) (x64) and [`51287815597`](https://github.com/snapetech-org/pleazyng/actions/runs/51287815597) (ARM). Package receipts/checksums are recorded below; these do not establish Tizen emulator, TV, or physical-device interaction. |
| Linux, Windows and macOS workspace views | Native window lifecycle checks passed. | Run [`51277506708`](https://github.com/snapetech-org/pleazyng/actions/runs/51277506708); this workflow does not launch the full application UI. |
| Source-level CI | PR checks passed. | Run [`51276812072`](https://github.com/snapetech-org/pleazyng/actions/runs/51276812072); analysis and test shards are not platform interaction qualification. |

This checkpoint leaves the overall goal open. In particular, the full Fold
rerun, Pixel Tablet rerun and iOS simulator run are active; Fire TV needs a
same-source rerun after its flow correction; Fire Tablet ARM64 did not reach
the app; and tvOS, Apple
devices, Linux ARM64, Windows/macOS full UI, Tizen interaction, webOS, Vega OS,
aerynOS and physical-device classes remain unqualified or separately blocked.

## Earlier execution checkpoint — 2026-12-23 08:38 UTC

The pushed QA branch is at product source `784ce2ef57d75a2a7f1550fb77c7547ddece7fc4`.
This checkpoint records exact-source execution evidence and keeps package,
platform, device and interaction results separate. The overall goal remains
open: the table and existing feature inventory below still contain unqualified
surfaces and device classes.

| Lane | Current result | Evidence and limits |
| --- | --- | --- |
| Android Pixel Fold x86_64, focused playback | Passed, workflow [`51277110415`](https://github.com/snapetech-org/pleazyng/actions/runs/51277110415) | Exact-source interaction APK built from `784ce2e`; `.maestro/media_flows/01_dv_uhd.yaml` passed against the fixture-backed app. APK SHA-256 `ac8f1e384a13bba068a692a80e9fb6141487ca0fd2c6d7b821bed75947daf5f0`. The separate posture-smoke APK came from older release run `50372806088`, so it is not exact-source release-package evidence. Raw Maestro log, command manifest, device log and APK receipts are retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/remote/run-51277110415/`. This validates emulator UI/media-track behavior, not native Dolby Vision display or physical Fold hardware. |
| Android Pixel Fold x86_64, full suite | In progress, workflow [`51287994284`](https://github.com/snapetech-org/pleazyng/actions/runs/51287994284) | Exact-source interaction APK; full `android-15` flow set and disposable profile regressions are selected. |
| Universal Pixel Tablet x86_64, TV alphabet focus | In progress, workflow [`51286034469`](https://github.com/snapetech-org/pleazyng/actions/runs/51286034469) | Focused exact-source A–Z D-pad regression flow, checking the earlier missing-letter-focus failure. This does not qualify Fire Tablet ARM64 or physical tablets. |
| Amazon Fire TV x86_64 | In progress, workflow [`51286089503`](https://github.com/snapetech-org/pleazyng/actions/runs/51286089503) | Full exact-source interactive lane. Physical Fire TV and store-signed package remain separate. |
| Android Automotive | Universal x86_64 in progress; Amazon ARM64 queued, workflow [`51286089652`](https://github.com/snapetech-org/pleazyng/actions/runs/51286089652) | Both lanes use exact-source interaction APKs; the ARM lane remains unqualified until it runs and completes. Neither establishes physical-vehicle or projection-mode behavior. |
| Amazon Fire Tablet ARM64 | In progress, workflow [`51286391718`](https://github.com/snapetech-org/pleazyng/actions/runs/51286391718) | Exact-source interactive workflow; package/store identity and physical device are separate. |
| Legacy Android API 28 x86_64 | In progress, workflow [`51286391918`](https://github.com/snapetech-org/pleazyng/actions/runs/51286391918) | Exact-source interaction APK and API 28 emulator lane. |
| iOS simulator | Queued, workflow [`51286327390`](https://github.com/snapetech-org/pleazyng/actions/runs/51286327390) | Exact-source app build and simulator interaction selected; no result yet. This does not cover physical iPhone/iPad or tvOS. |
| Apple iOS/macOS/tvOS compile | macOS active; iOS and tvOS canceled before any steps, workflow [`51277461618`](https://github.com/snapetech-org/pleazyng/actions/runs/51277461618) | The two canceled jobs had no assigned runner and no execution steps; this is not a compile pass or app failure. MacOS is still compiling. Signing and Apple simulator/device interaction remain separate. |
| Tizen x64 and ARM tester packages | Host validation passed in `51287450116` and `51287455693`, but package jobs were skipped by the public-only branch gate. Public tester-package reruns [`51287821290`](https://github.com/snapetech-org/pleazyng/actions/runs/51287821290) (x64) and [`51287815597`](https://github.com/snapetech-org/pleazyng/actions/runs/51287815597) (ARM) are active. | Exact QA source, no store build or Seller Office handoff. Tester TPKs are unsigned for Samsung device installation and do not establish Tizen emulator or TV interaction. |
| Linux desktop x64 | Debug app built from exact source `784ce2e`; executable SHA-256 `a91d0a49364126fed1c6bed96962c36f4118cb2ef6dc27802ff814831a68eb2`. | Under isolated Xvfb, fresh import, Jellyfin sign-in, local HTTP consent, Home, global search, result/detail, mark-watched and restore, download queue, Downloads, offline detail and delete/keep prompt were exercised. Offline playback stopped at the X11 host's missing Wayland video plane (`VIDEO_PLANE_UNSUPPORTED`), so it is an environment blocker, not a playback pass. Bundle check found the debug bundle lacks the locked `libmpv.so.2`; this is not release-package evidence. |
| Linux, Windows and macOS workspace views | Passed, workflow [`51277506708`](https://github.com/snapetech-org/pleazyng/actions/runs/51277506708) | Native workspace-window lifecycle only; the workflow does not launch or interact with Pleazyng's full UI. |
| Pull request checks | Passed, workflow [`51276812072`](https://github.com/snapetech-org/pleazyng/actions/runs/51276812072) | Generated/format/analysis and Flutter test shards passed; this is source-level evidence, not platform interaction qualification. |

The interaction-test APK above is a debug QA build from the exact product
source. Release run `50372806088` supplies an older release APK solely to the
posture/smoke portion of Android workflows; its success must not be attributed
to source `784ce2e`. Full exact-source platform release artifacts, all desktop
UI, tvOS, webOS, Vega OS, Linux ARM64, Tizen interaction, aerynOS installation,
physical hardware, connected-provider edge cases and the remaining controls in
the feature inventory are still open.

## Previous execution checkpoint — 2026-12-23 05:45 UTC

The QA branch `qa/headless-build-qualification-20261218` is pushed through
`5cb62b64b05cf11c3ad6c00abd2a11fd2d35e578`. It includes the RomM open-link
dialog lifetime fix and regression test, the TV library D-pad flow, and the
follow-up correction that keeps touch navigation as default and enables the
D-pad path only with `MAESTRO_TV_REMOTE_NAV=true`. The 26 Maestro flow-contract
tests, YAML parse, formatting, analysis, generated-file checks and commit hook
passed. Full pull-request validation run `51256870720` is still running; its
three Flutter unit/widget shards were active at this checkpoint.

The Linux x64 debug bundle from source `018e741b7ea3a1417c0f46f331862a1a6bac3d3d`
has SHA-256 `de5a22b322cfd5c8592dadba9de87e4cb1da1a024d3d8ce28e66bb3c73c27e0a`.
Under task-owned Xvfb `:3`, an isolated profile opened Games, opened “Open game
link”, submitted `not-a-game-link`, and returned to Games with the expected
invalid-link snackbar. Screenshots and the full app log are retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-game-link-fix/replay/`.
This qualifies that debug dialog path on Linux x64 only.

Completed emulator and desktop evidence from exact source
`018e741b7ea3a1417c0f46f331862a1a6bac3d3d`:

- Pixel Fold x86_64 run `51245355983` passed the focused UHD Dolby Vision/PGS
  track-switch flow. Universal Pixel Tablet x86_64 run `51245377002` passed the
  same focused flow. These do not cover every device interaction or physical
  display capability.
- Legacy Android API 28 x86_64 run `51245774030` passed its exact-source
  interaction lane. Universal Android Automotive x86_64 run `51245764132`
  passed service-first media discovery, launcher selection and parked setup.
  These do not qualify Amazon Automotive ARM64 or a physical vehicle.
- Hosted Linux x64, Windows 2025 x64 and macOS 26 workspace-view run
  `51245408044` passed native workspace lifecycle checks only, not full app
  screen or menu coverage.

Amazon Automotive ARM64 run `51245769302` failed before APK installation or app
interaction. The hosted ARM Mac booted the Android 36.1 Automotive ARM64 image
under TCG with no KVM and timed out after 45 minutes; the SDK also logged a
missing `devices.xml`. Earlier run `50765731021` showed the same no-KVM boot
failure. Evidence from `51245769302` is retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-51245769302-automotive-amazon/`.
This is an emulator-capacity blocker, not an app pass or an app failure.

Exact source `5cb62b64b05cf11c3ad6c00abd2a11fd2d35e578` is under requalification:

- Universal Pixel Tablet x86_64 run `51254100462`, Pixel Fold x86_64 run
  `51254713680`, and Fire TV x86_64 run `51256469424` are building or running
  the current-source interaction APKs. Fire Tablet ARM64 run `51256736512` is
  queued. The Fire TV run includes the touch-versus-D-pad correction.
- Unsigned iOS/macOS/tvOS compilation `51256207252` is running; compilation does
  not establish simulator interaction. The earlier iOS simulator interaction
  run `51245441685` is still running from source `018e741b7`.
- Public Tizen tester-package builds for x64 and ARM are running as
  `51255871128` and `51255886084`. Earlier Tizen run `51254667742` passed host
  checks but skipped package production; it is not package or emulator UI
  evidence.
- Fire TV D-pad requalification `51251564577` is also active from earlier
  source `0aaf4ff57255bb4d6a3b68084a7027dc2f393a2b`; it does not include the
  latest touch-versus-TV flag correction.

No physical iPhone/iPad, vehicle, signing, store, or other physical-device
qualification is claimed. Full Windows/macOS/Linux desktop UI, iOS/iPadOS and
tvOS interactive coverage, Linux ARM64, Automotive ARM64, Tizen emulator/device
interaction, webOS, Vega OS, aerynOS and remaining distribution build forms
still need artifact-specific evidence.

## Previous execution checkpoint — 2026-12-22 20:58 UTC

The QA branch `qa/headless-build-qualification-20261218` is pushed through
`33c88fce58427ce240f8302e3577c792024806b5`. Since the prior checkpoint,
`cf6091ad` corrected the Podcasts filter label from “All books” to “All” and
removed its unused audiobook-only locale key; `c71c29a` changed an unmatched
Podcasts search to its localized “No matching podcasts” state. Both focused
widget tests, locale generation and commit hooks passed. A Linux x64 debug build
with the same app source as `c71c29a` was replayed under task-owned Xvfb `:123`;
typing a nonexistent title displayed the corrected no-match message. The
retained screenshot is
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-extra-headless-20261222/podcasts-search-fix-after-no-match.png`
(SHA-256 `d93de615174a9e0ba4ef95e4b624220bf9504f292dd2929681f159d5ee84eede`).

`f0409b5` extended the alpha-rail regression to send D-pad Select and verify
that activation opens a `MediaDetailScreen`; this is a local Plex widget test,
not evidence for the Jellyfin Fold emulator failure. `202c42f` corrected a stale
QA guard test to match the existing fail-fast universal tablet groups.
`33c88fce` added text-input diagnostics to the Fold QA APK and an assertion that
selection mode is absent immediately before Center activation. These changes
and their local checks passed the commit hooks.

Earlier commits `b40d30b` and `dcba31b` still record the Add source stale-state
fix and TV Maestro URL assertion correction. Their regression tests and both
Maestro guard suites passed; both changes passed their full local commit hooks.

Commit `c55bfaf` adjusted the TV Maestro home check to accept icon-only TV
navigation and visible Home content. Commit `996f10b3` adds explicit checks
that the TV library flow has not entered selection mode before it returns from
the alphabet rail and opens a title. The flow-contract suite passed 22 tests;
the full commit hook passed code generation, localization hygiene, Python and
workflow guards, Dart analysis, unused-code and unused-file checks. No product
code changed in those two commits.

Commit `46725f67d` simplified the Fold alphabet-focus flow and removed its
open/close-and-refocus setup. Fold run `51111610344` from the preceding fuller
flow reached M and Z, returned left to the grid, then failed when Center entered
the `0 selected` toolbar instead of opening item details. Its UI hierarchy is
retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-51111610344-fold-artifacts/`;
the screenshot capture did not produce a valid PNG. Follow-up run
`51130185781` used the simplified flow and failed earlier: after 12 Down presses,
its hierarchy showed the media grid scrolled to cards from `November Node 2`
through `Tango Track`, not `Mike Matrix`. No app crash was recorded. This was a
flow setup failure, not evidence of a product defect. Its captured UI hierarchy
and logs are retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-51130185781-fold-artifacts/`;
the screenshot capture again did not produce a valid PNG.
Dispatch `51129081874` failed before checkout because the source SHA was
abbreviated; its small failure artifact is retained under
`run-51129081874-fold-dispatch-failure/`. Corrected full-SHA run
`51130185781` completed its hosted x86_64 Pixel Fold run from source
`46725f67d43b480a4ad7082669d80df84e59dc05`; setup, exact-source APK compile,
emulator creation, release posture smoke and Jellyfin fixture build passed.
The interactive flow failed as described above.
The flow now restores the previous focus setup by opening and closing the
initial title details before entering the alphabet rail, and the Maestro
contract guards this setup. The corrected-flow Fold run `51145437841`, from
exact source `4d2bb2d8afb41057343db0488b36dad73cb5b701`, completed with failure:
after returning from the Zulu alpha rail, Center left the app in bulk selection
mode (`0 selected`, `Cancel`, `Selection actions`) instead of opening details.
Its hierarchy and screenshot are retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-51145437841-fold-artifacts/`.
The local Plex widget activation test passes but does not qualify this
Jellyfin-backed emulator path. Exact-source diagnostic rerun `51166725957` uses
`33c88fce58427ce240f8302e3577c792024806b5`; at this checkpoint its same-source
interaction APK build is in progress. The preceding Fold activation failure
remains unresolved and the Fold lane is not qualified.

Current-source cross-platform follow-ups were also dispatched once: iOS/iPadOS
simulator run `51168041862` is queued, and Linux/Windows/macOS workspace-view
run `51168035154` has Linux and Windows jobs running with macOS queued. These
are scoped to simulator entry flows and native multiwindow lifetimes; neither
represents complete platform UI coverage.

The b40d30b Linux Xvfb replay now also covers Open media modes, playlist and
device pickers, saved-favorite empty state, all three optical-disc actions,
and all ten local-conversion output presets. The MP4 H.264/AAC default was
restored; the file picker opened and canceled, and Convert stayed disabled
without a selected input. DVD, Blu-ray and Audio CD each returned the expected
unavailable-source state because the Xvfb host has no optical drive. The Wi-Fi
transfer route displayed its security-choice dialog; canceling it left the
transfer stopped. No upload listener on a non-loopback address was started.
Screenshots remain under the Linux evidence directory listed below.

The additional Appearance pass exercised Fit to my screen edge selection and
increment/decrement controls, then canceled the calibration; all five display
scales were selected and 100% restored. Grid/list mode, compact/comfortable
density, tight/normal/spacious spacing, all three episode poster styles,
episode numbers, season posters, spoiler hiding and watched indicators were
exercised and returned to baseline. Screensaver timing choices (1, 5, 10, 15,
30 and 60 minutes) and its library selector were opened; 5 minutes was
restored, the screensaver stayed off, and the isolated profile had no connected
libraries. Continue Watching card size and the Continue Watching, episode and
hero-card actions were exercised and restored. Home Layout's row lock, Home,
Hero and auto-slide flags, row reordering and custom-row category picker were
also exercised. Original Continue Watching → Next Up order, Home-row selection,
hero action and TV-loop setting were restored; no custom row was saved.

The rest of the Appearance pass exercised and restored Hide watched items,
Use Home Layout, server names on hubs, theme songs, empty-library visibility,
sidebar pinning, server grouping, unwatched counts and Live TV's favorite-only
default. Parental Controls opened the Set PIN keypad and canceled before any
digits were entered; parental controls remained off. The Connectors catalog's
All, Servers & live TV, Files & storage, Reading & audio, Tracking & requests,
Games and Cloud streaming filters all opened. Stremio-compatible add-ons
opened, but its retry confirmed that the isolated D-Bus session still has no
Secret Service; import and manifest-add actions remained disabled. No
connection or account was added. Screenshots are in the Linux evidence folder,
including `qa-parental-controls-setup-canceled.png`,
`qa-stremio-retry-secret-service.png` and `qa-connectors-*.png`.

The BookOrbit empty-submit UI check found that a new source's missing password
was incorrectly labeled as a reconnect authentication failure. Commit
`3ec46dfa1` changes it to the localized required-field message and adds a
widget regression. `flutter test --no-pub
test/screens/sources/add_source_screen_tv_focus_test.dart` passed both tests.
A Linux x64 debug build and relaunch on task-owned Xvfb `:122` confirmed the
empty submit now says “Password is required”; the form was canceled with no
source saved. The executable SHA-256 is
`412bc2dcd7f29272c1a59d98835025ba3976b3a2df96f4a00c2326805e8f0954`; build
output resolves to
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-exact-ec2c733/linux/x64/debug/bundle/pleazyng`.
Screenshots are under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-bookorbit-password-fix/`.

With **Force TV mode** set off in the isolated Linux profile and the app
restarted, Media tools became available. Capture source discovery showed only
the Xvfb screen; audio choices were No audio and Default audio input, and the
15/30/60 fps menu was exercised and restored to 30. Start recording opened the
GTK save picker and was canceled before an encoder or output file was created.
Preview returned to Open media with “source unavailable”; the X11 MPV path
logged that it needs a Wayland session. A nested Wayland attempt has no input
or capture protocols, so preview remains an Xvfb limitation pending a working
Wayland or device lane. In Share, the local-file picker opened and was
canceled, leaving Start sharing disabled with no non-loopback listener.

Extensions and CLI opened its empty extension state. The manifest picker opened
and canceled; the sample command copy button showed its confirmation and
placed the displayed `python3 tools/plezyctl search ... --open` command on the
isolated clipboard. No manifest was imported and no endpoint was searched.
Evidence is under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-current-source-b40d30b01/`.

The task-owned Xvfb app was also left on Find your next, explicitly focused by
X window ID, and sent Escape twice. The first key returned to History and the
second to Music. This verifies route Back when the headless app window has
focus; earlier untargeted keys did not establish a product navigation failure.
Screenshots `find-next-after-focused-escape.png` and
`find-next-after-second-escape.png` are in the same evidence directory.

The Fire TV emulator runs `51090416830` and `51108664842` both passed fresh
authentication choices and reached the TV Home route. Run `51090416830` failed
the phone-style `Discover` label assertion; its screenshot actually shows the
TV rail's Home icon and shelf headings, but no catalog titles except `Maestro
Show`. Run `51108664842` used the corrected selector and exact workflow source
`c55bfaf`, passed the signed Fire TV package smoke test and Android TV remote
input, then failed the onboarding title assertion after sign-in. Its failure
screenshot and accessibility tree again show shelf headings, blank movie and
music cards, and only `Maestro Show`. A separate app log entry says there are
zero on-deck items; it does not explain the recent-shelf failure. This is a
real unresolved Home/catalog result, but current evidence does not yet
distinguish app behavior from Jellyfin fixture indexing. The run artifact
is retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-followup-20261222/firetv-failed/`.
The first requalification dispatch, run `51104821360`, supplied a mistyped
source SHA and failed checkout before app tests. Its log remains under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-followup-20261222/`.

| Lane | Current result | Scope and evidence |
| --- | --- | --- |
| Amazon Fire TV | Corrected-source run [`51108664842`](https://github.com/snapetech-org/pleazyng/actions/runs/51108664842), source `c55bfaf238dafb3f3ab2528463ac6feba4cb0a93`, failed | Hosted Android TV x86_64 emulator. Signed Fire TV install/launch and D-pad smoke passed; Maestro authentication and server sign-in reached Home, but the seeded movie titles were absent and the flow failed at `Alpha Archive`/alphabet title assertion. Failure artifact is retained in `run-followup-20261222/firetv-failed/`. App versus fixture indexing remains unresolved. This does not qualify a physical Fire TV. |
| Android Fold | Exact-source diagnostic run [`51166725957`](https://github.com/snapetech-org/pleazyng/actions/runs/51166725957), source `33c88fce58427ce240f8302e3577c792024806b5`, in progress | Hosted x86_64 Pixel Fold. The same-source interaction APK build is running after release APK posture smoke and Jellyfin fixture setup. A pre-activation `Select items` assertion and text-input diagnostics were added to locate the state transition. Corrected-flow run [`51145437841`](https://github.com/snapetech-org/pleazyng/actions/runs/51145437841), exact source `4d2bb2d8afb41057343db0488b36dad73cb5b701`, failed because Center left the app in bulk selection mode (`0 selected`, `Cancel`, `Selection actions`) instead of opening title details. Its hierarchy and screenshot are under `run-51145437841-fold-artifacts/`. Earlier runs [`51111610344`](https://github.com/snapetech-org/pleazyng/actions/runs/51111610344) and [`51130185781`](https://github.com/snapetech-org/pleazyng/actions/runs/51130185781) respectively reached the same Center failure and failed earlier because they did not establish a known grid focus. The local Plex widget test verifies Left focus restoration and Center activation, but Jellyfin emulator activation remains unqualified. |
| Universal Android Pixel Tablet | Exact-source run [`51090418640`](https://github.com/snapetech-org/pleazyng/actions/runs/51090418640), source `dcba31b`, failed after six real-catalog flows passed | Hosted x86_64 Pixel Tablet emulator. The TV library-focus flow later failed to find `Mike Matrix` after six D-pad Rights and twelve Downs; its screenshot shows the visible `Select items` control focused in the scrolled grid, with no Mike title. Evidence is under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-followup-20261222/pixel-tablet-failed/artifacts/`. This is not a confirmed app defect and does not qualify Fire Tablet ARM64 or physical tablets. |
| Amazon Fire Tablet | Run [`51090515956`](https://github.com/snapetech-org/pleazyng/actions/runs/51090515956), source `dcba31b`, cancelled before runner assignment | The ARM64 hosted lane had no runner name or executed steps; this is a capacity/dispatch blocker, not an app result. Older x86_64 Pixel Tablet evidence does not qualify this package or architecture. |
| Legacy Android API 28 | Exact-source run [`51090515657`](https://github.com/snapetech-org/pleazyng/actions/runs/51090515657), source `dcba31b`, passed | Hosted Android 9 x86_64 emulator. The release APK smoke and API 28 playback flow passed; physical devices remain untested. |
| Android Automotive universal | Exact-source run [`51090516441`](https://github.com/snapetech-org/pleazyng/actions/runs/51090516441), source `dcba31b`, passed | Hosted x86_64 Automotive emulator. The release and same-source APKs passed service-first MediaBrowser discovery, media-host launch and parked setup. This is not the complete Automotive UI, Android Auto projection or a physical vehicle. |
| Android Automotive Amazon | Run [`51090515746`](https://github.com/snapetech-org/pleazyng/actions/runs/51090515746), source `dcba31b`, cancelled before runner assignment | The ARM64 hosted lane had no runner name or executed steps; this is a capacity/dispatch blocker, not an app result. The universal Automotive result does not qualify it or a physical vehicle. |
| iOS/iPadOS simulator interaction | Current-source run [`51168041862`](https://github.com/snapetech-org/pleazyng/actions/runs/51168041862) queued | The run targets the simulator entry flow at source `33c88fce58427ce240f8302e3577c792024806b5`. Earlier follow-up [`51109721797`](https://github.com/snapetech-org/pleazyng/actions/runs/51109721797) passed iPhone and iPad authentication/server-choice entry flows using product source `b40d30b012118c51a5fbb3c25632973c7c06b2bc` and workflow source `c55bfaf`; its artifact is under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-51109721797-ios-artifacts/`. This does not cover all iOS/iPadOS features, physical devices, macOS or tvOS. |
| Tizen x86 and ARM packages | Build/package runs [`51112541246`](https://github.com/snapetech-org/pleazyng/actions/runs/51112541246) and [`51112575262`](https://github.com/snapetech-org/pleazyng/actions/runs/51112575262), source `996f10b3`, passed | Both public-runner tester/package lanes passed, one x86 and one ARM. This is packaging evidence only; neither Tizen emulator interaction nor physical Samsung TV interaction was run. |
| Linux desktop x64 | Focused UI replay at app source `b40d30b012118c51a5fbb3c25632973c7c06b2bc` | Flutter 3.47.1 / Dart 3.13.1 debug app under task-owned Xvfb `:122`, private D-Bus and separate app profile. Replayed source validation and switching, SFTP/NFS/OPDS/Google Drive/OneDrive/S3/Audiobookshelf forms and safe pickers. Open media covered stream, playlist, device files, saved favorites and optical-disc modes; empty playlist validation worked, pickers opened/canceled, and all three disc choices reported no source on the drive-free host. All ten conversion presets were selected and restored; no input or output was used. Wi-Fi transfer security was canceled before binding. Media Tools Capture discovery and FPS/audio choices, canceled recording picker, Share file picker/disabled action, Extensions manifest picker and CLI copy affordance were also exercised. Appearance covered System/Light/Dark/OLED, grid/list, density, spacing, poster style and display scales. Home Layout toggles, reorder, add/remove custom row, reset confirmation and Fit to screen controls were exercised and restored. General language/region/metadata/startup and fullscreen controls were exercised and restored. Settings Search filtered `subtitle` results and opened Subtitle Styling; ASS override choices, font size, text/border/background color pickers, position, margins, bold/italic, border size and background opacity were exercised. Font size 38→42→38, background opacity 0→25→0, ASS override values and toggles all returned to their starting values. Accessibility additional text size, bold interface text, high contrast, reduced motion and larger touch-target controls were exercised; all temporary values were restored. Video Playback audio, volume, video/music quality, codec, subtitle, language-order and seek settings were exercised; Small Skip Duration returned to 10 and Large Skip Duration was verified at 45 then restored to 30. Screenshot `video-fetch-preferred-subtitles-off-final.png` confirms the subtitle-fetch toggle returned off. Escape returned Find your next → History → Music after explicit window focus. X11 MPV preview reports it needs a Wayland session; the nested Wayland test session lacks input/capture protocols. No provider credentials, connected sources, extension search, recording, playback or listener were created. Screenshots are under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-current-source-b40d30b01/`. This remains focused debug-app evidence, not release-build, playback, GPU, service-connected or complete Linux coverage. |
| Linux, Windows and macOS workspace-window checks | Current-source run [`51168035154`](https://github.com/snapetech-org/pleazyng/actions/runs/51168035154), source `33c88fce58427ce240f8302e3577c792024806b5`, in progress | Hosted Linux x64 and Windows 2025 native workspace lifecycle jobs are running; macOS 26 is queued. Earlier run [`51109721809`](https://github.com/snapetech-org/pleazyng/actions/runs/51109721809) passed Linux and Windows but its macOS job was canceled. This workflow qualifies same-engine workspace views only, not full app screen/menu interaction. Windows and macOS product UI remain unqualified. |
| Linux service-dependent UI | Blocked in the isolated profile | Manage streaming services reports that saved streaming settings cannot be unlocked because this isolated D-Bus session has no Secret Service. No credentials or source were saved. No connected media libraries are available for screensaver selection or live source-backed flows. |
| Other desktop, mobile, TV and device forms | Not fully interactively qualified | Full Windows and macOS desktop UI, the remaining iOS/iPadOS features, tvOS, Linux ARM64, Tizen emulator/device UI, webOS, Vega OS, aerynOS and physical devices remain open. Native-host checks, source tests, package builds and emulators remain separate evidence. |

The goal remains open. A screenshot or a settings route interaction does not
qualify media playback or the rest of the app. Claims continue to distinguish
source SHA, artifact form, CPU architecture, emulator/simulator and physical
device evidence.

## Earlier execution checkpoint — 2026-12-22 11:16 UTC

The QA branch `qa/headless-build-qualification-20261218` is pushed at
`da93dea9e7b43868da04170b58126a08fe6f9b22`. This turn added `f5eb571` to keep
every codec interaction fixture alive for the configured 300-second playback
checks, then `da93dea` to fix a TV onboarding Back loop that caused repeatable
Fire TV Android ANRs. The tablet and Fire TV exact-source retests are still
running; neither fix is counted as device requalified until its relevant run
finishes. Release APK input run `50372806088` remains older-source signed-package
smoke only. Each interaction app is built from the source SHA shown below.

| Lane | Current result | Scope and evidence |
| --- | --- | --- |
| Universal Android Pixel Tablet | Exact-source run [`51038892733`](https://github.com/snapetech-org/pleazyng/actions/runs/51038892733) in progress at `f5eb571` | Hosted x86_64 tablet emulator. Earlier run `51020814915` passed auth/basic (9/9), Jellyfin (2/2), and UHD Dolby Vision, but its Web Dolby Vision EAC3 Atmos/SRT fixture ended during track switching. `f5eb571` extends all configured codec fixtures; this is the exact-source retest. Does not qualify Fire Tablet ARM64 or physical tablets. |
| Android Fire TV | Exact-source run [`51042694216`](https://github.com/snapetech-org/pleazyng/actions/runs/51042694216) in progress at `da93dea` | Hosted Android TV x86_64 emulator. Run `51027058447` installed and launched the signed Fire TV APK and passed D-pad smoke, but Back from Jellyfin credentials caused two app ANRs. The source fix changes intercepted TV form Back callbacks to leave the form rather than re-enter `PopScope`; 10 focused widget tests and formatting passed before push. Physical Fire TV remains untested. |
| Android Fold | Exact-source run [`51042928379`](https://github.com/snapetech-org/pleazyng/actions/runs/51042928379) in progress at `da93dea` | Hosted x86_64 Fold emulator with the selected shared app interaction suite. Emulator results do not qualify a physical Fold. |
| Android Automotive universal | Exact-source run [`51042953830`](https://github.com/snapetech-org/pleazyng/actions/runs/51042953830) in progress at `da93dea` | Hosted x86_64 Automotive emulator. Earlier source `20fde63` passed MediaBrowserService-first startup, media-host and parked-setup checks plus Maestro setup; that does not qualify the current source, Android Auto projection, Amazon ARM64 or a physical vehicle. |
| iOS/iPadOS simulator | Exact-source run [`51042978877`](https://github.com/snapetech-org/pleazyng/actions/runs/51042978877) queued at `da93dea` | Waiting for a hosted macOS runner. Older simulator evidence and previous no-runner attempts remain historical only. Simulator results do not qualify iPhone/iPad hardware, macOS desktop or tvOS. |
| Android legacy API 28 | Older exact-source emulator run [`51013770664`](https://github.com/snapetech-org/pleazyng/actions/runs/51013770664) passed at `8e14...` | Android 9 x86_64 emulator only; not requalified at `da93dea`. |
| Amazon Fire Tablet ARM64 and Automotive Amazon ARM64 | Not qualified | Prior hosted macOS ARM emulator attempts failed before guest boot because hardware acceleration was unavailable. Universal x86_64 evidence does not qualify Amazon package or ARM64 architecture. |
| Linux desktop x64 | Partial headless interaction, app source `1b3a3fd` | Flutter 3.47.8 debug bundle launched under task-owned Xvfb `:99`; exercised onboarding, Files and books, public libraries, Open Library search/title links, plan-label persistence/country changes, Podcasts search, Comics and Audiobooks forms, and GTK file picker open/cancel. Evidence is under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-current-1b3a3fd4/`. This remains exploratory coverage, not a full Linux control inventory or release-build qualification. |
| Linux service-dependent flows | Blocked in isolated VM | The task D-Bus session lacks `org.freedesktop.secrets`, so streaming-settings unlock and source credential persistence could not be qualified. No credentials were entered and no source was saved. GTK file and folder pickers opened and canceled normally after correcting the test launch environment. |
| Desktop native host probe | Linux, Windows and macOS workspace/view checks passed; run [`50989428138`](https://github.com/snapetech-org/pleazyng/actions/runs/50989428138) | This probe compiled production native hosts and exercised workspace/view lifetimes. It did not launch the full Pleazyng desktop app or qualify its UI. Windows/macOS desktop interaction remains open. |
| Linux ARM64, tvOS, Tizen, webOS, Vega OS, aerynOS, remaining desktop and device forms | Not fully interactively qualified | Builds, native host probes, emulators and physical devices remain separate evidence. The Windows x64 Wine attempt rendered black and exited with swap-chain/EGL allocation errors; that is not native Windows UI evidence. |

The goal remains open. These exact-source jobs are selected interaction suites,
not proof that every screen, feature, device, build architecture or physical
hardware form has been exercised. Run evidence and outputs are retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/` by run ID.

## Current inventory

At the audited source baseline, the repository contains 289 Dart files under
`lib/screens`, 227 under `lib/widgets`, and 169 under `test/screens`. These
counts describe source size; they do not represent complete feature or control
coverage. The product also has nine main navigation destinations: Discover,
Explore, Libraries, Live TV, Search, Downloads, Settings, Games and Requests.

Existing Maestro interaction coverage is grouped as follows:

| Suite | Flows | Current scenarios |
| --- | ---: | --- |
| `.maestro/flows` | 10 | Authentication choices, onboarding, home, library details, search, playback, downloads, profiles/settings, logout, offline playback and Android Back |
| `.maestro/real_flows` | 2 | Imported media catalog and music grouping/reload behavior |
| `.maestro/media_flows` | 6 | Dolby Vision, AV1, H.264, HEVC, audio and subtitle sample playback |
| `.maestro/regression_flows` | 10 | Profile isolation/teardown, TV focus and keys, next episode, recovery, sheet dismissal, track choice, localization and TV settings |

Reusable flows in `.maestro/subflows` provide onboarding and settings setup;
they are helpers rather than additional user scenarios. Before this change,
the Android CI group definitions existed in `scripts/maestro/run_maestro_ci.py`
but no workflow ran them against a release artifact.

## Platform and build-form status

| Platform/build form | Interaction qualification | Status |
| --- | --- | --- |
| Android x86_64 release APK, Pixel Fold emulator, Android 36 | Fold posture smoke against the exact release APK; broader flows against a same-source QA APK with Maestro timing | Runs `50493330471` and `50497445603` passed posture, core and real-catalog flows but failed in codec-sample track selection against the older release APK. Commit `c78a73ca2` reserves the Cast button's space before it appears and adds a geometry regression test. Run `50504079791` passed posture, built the same-source QA APK and passed all nine core flows, then stopped at Docker fixture startup for the catalog suite (exit 125). Commit `0b39ed60f` adds per-invocation fixture names and reports Docker startup errors. Run `50510097359` failed before checkout because the supplied source ref was abbreviated to `0b39ed60`; it did not test the app. Full-SHA Fold run `50510577173` from source `0b39ed60fc78daddadd1a27dabce6e41a4487505` passed posture checks, all nine core flows, and both catalog flows. It passed the UHD Dolby Vision media flow, then failed the web Dolby Vision audio/subtitle flow because the chapter sheet opened where the track panel was expected. Chapter metadata had inserted a toolbar button after the first frame and shifted the track selector. The player now reserves that slot while chapter or seekability data is loading; a geometry regression test passes, and the media flow rejects the wrong sheet. Full retest is pending. Exact-source run `50567656382` passed posture and seven core journeys, then exposed a Maestro navigation assertion that expected Connectors after only one Back from Game connections; the captured screen shows Games. Run `50582416715` from source `5afe62144e99b1f38ac2ff72d344d1ce582663e5` passed browse, search, playback, downloads and profiles/settings, then failed logout after six Back presses left Pleazyng at the Android launcher. The settings flow now returns to Home explicitly and the logout flow no longer repeats Back; exact-source retest is pending. Exact-source run `50587961142` from source `62d1803245527fb478f3a879199cd093d5b3c667` failed during the Web Dolby Vision EAC3 Atmos and SRT track flow. The first HLS segment returned HTTP 500 after a later track request canceled the active transcode; the hosted Fold transcode took about 46 seconds. The app now waits for the replacement file-load boundary before another source switch, and the codec flows allow 90 seconds for track UI to return. Focused regression and flow-contract tests pass. Run `50598107136` later failed in Manage profiles and open settings before its diagnostics could finish. Exact-source run `50629122716` from `3ecb172e422631f100b6b3fdefac908475378f88` failed in the same profile/settings journey and reported `emulator-5554 not found`; its diagnostic capture stalled, but job logs, emulator output and evidence artifact are retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50629122716-fold-artifacts/`. Full-SHA Fold run `50636391889` from `ffe4cb2de5c7ba2fe70b5f43fe30ffc417b34ead` passed posture, all nine core flows, and both real-catalog flows, then failed on the first UHD Dolby Vision / TrueHD / PGS flow while the player showed its loading spinner and no Pause control. The captured Jellyfin log shows a CPU HLS transcode start with no transcode error; the Maestro wait timed out at 10 seconds before first-frame playback. Screenshot, hierarchy, device logcat, server log and run log are retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50636391889-fold-artifacts/`. The codec-open flow now allows 60 seconds for this transcode-backed startup and has a focused contract assertion; clean retry `50642519699` from source `85782979ce70c61d359b41c31e9d4a562f3eeef3` passed posture, all nine core flows and both catalog flows, then failed the first UHD codec flow after an audio-track selection. The screen exposed `Hide playback controls`, while the shared Maestro helper waited only for `Show playback controls`; screenshot, hierarchy, logcat and Jellyfin logs are retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50642519699-fold-artifacts/`. The helper now accepts either state and taps only when controls are hidden; focused contract tests pass. Dispatch run `50649892990` failed before checkout because the supplied source SHA `f68ef9738c706346206933241b02d8a8eed2a111` did not match the pushed commit `f68ef97383b4554002c6ef82223d14228ebd60dd`; it did not test the app. Its failure log is retained at `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50649892990-fold-failed.log`. Corrected full-SHA Fold run `50650228488` uses the verified pushed source `f68ef97383b4554002c6ef82223d14228ebd60dd` and is queued. Full Android UI coverage remains incomplete |
| Android legacy API 28 | Install and launch the selected x86_64 release APK, then run the source-matched Maestro playback journey against the local fixture on an API 28 x86_64 emulator | Explicit hosted target `.github/workflows/android-legacy-interactive-qa.yml` is routed from `foldable-android.yml`; workflow security, action pins, and nine Android workflow contract tests pass. Exact-source run `50624700896` passed install/launch and the playback journey on API 28 x86_64; hashes and evidence are recorded below |
| Android TV | Keyboard/focus regression flows run on a phone emulator; a settings-navigation flow has a separate device target | Exact-source run `50624121402` exercised the signed Fire TV build in an Android TV emulator and passed D-pad navigation plus 132 settings-flow commands; Google TV/Play build and physical-device coverage remain open |
| Amazon Fire TV signed release build | Signed ARM Fire TV package and matching signed x86_64 emulator package; install/Leanback/D-pad smoke and settings navigation | Run `50481442123` installed the exact signed package and passed Leanback launch, D-pad navigation, and the covered settings flow on the x86_64 emulator. Exact-source run `50588112397` verified and exercised the signed build pair from release run `50372806088`, then built the same-source QA APK from `62d1803245527fb478f3a879199cd093d5b3c667`; both passed emulator setup and D-pad navigation, and all 132 executed settings-flow commands completed. Evidence is retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50588112397*`. This is narrow emulator coverage; physical Fire TV and full feature coverage remain open |
| Android tablet / foldable | Pixel Fold posture and app flows; signed Amazon Fire Tablet APK on a Pixel Tablet ARM64 emulator | Fold runs `50493330471` and `50497445603` passed posture, core and real-catalog flows before failing in codec-sample track selection. Run `50504079791` passed posture and all nine core flows, then stopped at fixture startup before catalog/media/regression flows. Run `50510097359` failed before checkout because the source ref was abbreviated; Fold run `50510577173` passed posture, core, and catalog checks but failed in media track selection; the toolbar geometry fix and focused regression test are in place, with a full retest pending. Tablet run `50457224671` verified the signed APK and receipt but its hosted ARM64 emulator did not boot under TCG, so the app was not installed. Amazon Vega is not covered |
| Universal Android Pixel Tablet x86_64 | Universal x86_64 release APK authentication flow; full Maestro and profile groups on a same-source QA APK | Run `50510637290` installed the exact release APK and passed seven core flows; its logout flow failed in setup because it re-onboarded from an authenticated route and then expected Discover without returning from a detail route. Run `50510113653` failed before checkout on an abbreviated source ref and did not test the app. The canceled predecessor `50507740331` stopped while building the QA APK before app-level tests. Exact-source run `50567656415` passed authentication, onboarding, library, search, playback, downloads and Android Back, then failed in settings navigation. Run `50582423243` from source `5afe62144e99b1f38ac2ff72d344d1ce582663e` failed Jellyfin onboarding: Enter submitted the form, then Maestro tapped a disabled Sign in button and landed on a media-detail page. The flow now hides the keyboard and taps Sign in once, then handles HTTP consent; its contract test passes, with exact-source retest pending. This lane does not qualify Fire Tablet ARM64 or Amazon Vega. Exact-source run `50587968376` from source `62d1803245527fb478f3a879199cd093d5b3c667` passed core and real-catalog flows, then failed in UHD Dolby Vision TrueHD and PGS track switching. App logs show HTTP 500 for the first HLS segment during a replacement transcode, followed by invalid HLS track/segment errors after the next selection; run `50598109378` later passed the UHD PGS track flow but failed the next codec flow while waiting for its startup state; the failure screenshot in `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50598109378-tablet-artifacts/` shows Discover after the 30-second assertion expired. Current source `3ecb172e422631f100b6b3fdefac908475378f88` has a 60-second startup wait. Exact-source run `50629122514` from that source failed the first UHD track flow after the 32-second fixture finished while Maestro waited 74 seconds for controls; the retained Jellyfin log shows no transcode error; evidence is under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50629122514-tablet-artifacts/`. The shared codec-open flow now pauses short fixtures before track checks in commit `ffe4cb2de`; the flow contract test passes. Full-SHA Pixel Tablet run `50636388928` from `ffe4cb2de5c7ba2fe70b5f43fe30ffc417b34ead` completed APK installation and its interaction suite, then failed in the first UHD Dolby Vision / TrueHD / PGS flow while the player showed a loading spinner and no Pause control. The retained run evidence under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50636388928-tablet-artifacts/` shows the same CPU-transcode startup timeout as Fold; its first-frame wait was 10 seconds. The 60-second wait in `85782979ce70c61d359b41c31e9d4a562f3eeef3` passed through Android setup in run `50643538684`; its broad interaction suite is active on that pre-helper-fix source |
| Android Automotive | Universal music APK and signed Amazon Automotive APK; service-first media host and parked setup flow | Universal x86_64 runs `50497464762` and `50574699262` passed the 12 emulator/service checks and Maestro parked setup. Run `50555745765` passed these checks against the exact release APK (SHA-256 `53313fac744b6f0f36b752a494d537e3384982796e8c86a27ba34389ac6d6415`) and a same-source QA APK (SHA-256 `c51cc75d360b47762ec17254269b57b9d8686588b3d381cf90e8370c3f6f45c6`) from `98871fbc28a9789324b0e1b002fb80045a011da8`. Run `50574699262` built and installed the same-source QA APK from `676eac2ac264e1b15acb537287a02b82c8a52196` and passed service-first and parked setup on the universal x86_64 emulator. Exact-source run `50588119253` from `62d1803245527fb478f3a879199cd093d5b3c667` also passed the release APK's 12 emulator/service checks and the same-source APK's 11 checks, plus the parked setup Maestro flow on both APKs. Evidence and hashes are retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50588119253*`. The Amazon ARM64 lane remains unqualified because compatible virtualization is unavailable; this does not qualify an OEM vehicle or Google Play AAB installation. Exact-source run `50631838816` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50631838816), app source `3ecb172e422631f100b6b3fdefac908475378f88`) passed all 12 release-APK checks and all 11 same-source APK checks, plus the parked setup Maestro flow on both packages. The same-source APK SHA-256 is `d1d2cd8cb7d6168c673058afbef4b74ae1d6fc78054df564855eeb8f8382688b`; evidence is retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50631838816-automotive-artifacts/`. This covers the universal x86_64 form only; the Amazon ARM64 lane was skipped and remains unqualified |
| Amazon Fire Tablet and Amazon Vega forms | Signed Fire Tablet APK has an ARM64 Pixel Tablet emulator lane; Amazon Vega has no interactive device lane | Fire Tablet run `50556664292` reverified the signed APK and provenance receipt, then its hosted macOS ARM64 emulator failed to boot under TCG without KVM/HVF; the APK was not installed. The timeout log and emulator output are retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50556664292*`. No compatible accelerated lane is currently established, so Fire Tablet remains unqualified. Amazon Vega is not qualified |
| iOS simulator | Verified simulator app on hosted iPhone 17 Pro / iOS 26.5, fresh-install authentication/server-choice flow | Runs `50489202958`, `50553187364`, and exact-source run `50561761116` passed iPhone authentication and server-choice. Run `50567656403` also passed iPhone, but reused the older app produced by release run `50372806088` (source `0c8dbb685fafe6cb6af65e152f853143391c1ec7`), not this branch's source. Exact-source run `50574838235` stopped before compiling the app because its hosted macOS runner had no Xcode 27.1 Duo SDK. Commit `065bc41b7` selects installed Xcode 26.5 without the device-archive-only Duo gate; corrected run `50576613541` passed iPhone and iPad authentication/server-choice on source `4688208a45d48d82cfeedd1287c7c33cc31dd957`. Remaining iPhone functions and controls are unqualified. Exact-source run `50588098670` built the simulator app and logged the authentication/server-choice assertions, then Maestro/XCUITest stalled with `Request for isScreenStatic failed (500)` before the lane completed. This is recorded as a simulator-driver failure after app assertions, not a passing run; full-SHA run `50598111435` later failed the iPhone authentication flow after Connect to Jellyfin because Add Jellyfin server did not appear. Exact-source run `50629928627` from product source `3ecb172e422631f100b6b3fdefac908475378f88` built and uploaded the simulator app, then failed before interaction because the consumer compared the producer workflow SHA (`f48cb7ca7cf4345d08eff1c71f9568a914ffc9a9`) with the product source SHA. The retained app receipt, bundle identity and archive digest verify successfully under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50629928627-ios-artifacts/`. Commit `cb0a6ae73` now reads the selected run's workflow SHA from GitHub Actions and preserves the separate exact product-source checkpoint. Reuse run `50639645456` passed the producer/artifact gate and the iPhone authentication/server-choice flow. On iPad it reached and verified the server form, then the Back tap left that form visible with the software keyboard open; the final Sign in assertion failed. The failure screenshot and Maestro/XCTest logs are retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50639645456-ios-artifacts/`. The iPad flow now hides the keyboard and targets the page arrow by position; A fresh exact-product retest, run `50646427202`, was dispatched from workflow revision `fc32ab8d059ad5be00e10a4d79ebc42d4649d8ee`, reusing verified simulator app producer run `50629928627` attempt 1; the result is pending |
| iPadOS | Verified simulator app on hosted 13-inch iPad / iOS 26.5, fresh-install authentication/server-choice flow | Run `50489202958` passed the flow. Run `50553187364` exceeded its 10-minute Maestro step limit while the slow iPad accessibility hierarchy was still being read; retained logs show the final return-to-sign-in assertion completed only after the CI timeout. The step limit is now 20 minutes in commit `ac65fc74c`. Run `50558791719` from exact app source `fe9b3ec3fde81ec2b88897569fba385341da5f41` initially failed after tapping `Connect to Jellyfin`, but the clean exact-source retry `50561761116` passed all iPad authentication and server-choice steps. Run `50567656403` used the older release app noted above; after the iPhone flow passed, the iPad simulator became unreachable during its first accessibility hierarchy read. Exact simulator screenshots, XCTest runner logs and app logs are retained in the run artifact. Run `50576613541` also passed iPad authentication and server-choice on workflow source `4688208a45d48d82cfeedd1287c7c33cc31dd957`; these narrow flows do not qualify other iPad functions or controls |
| tvOS | Native build and reliability checks exist; no complete UI interaction run is recorded here | Not yet qualified |
| Linux x64 / arm64 | Build, native and Flutter tests; desktop launch and interaction | Linux x64 release artifact and local source builds received exploratory click-through under isolated Xvfb, including navigation, media, settings, profiles, playback quality and audio menus, accessibility, language/RTL, themes and IPTV/lending forms. A blank custom public-library form exposed a generic error; commit `efa62f20097129d75e30497b2b062d0e9d0a59cc` adds field-level name and HTTPS validation with focused tests. After rebuilding that source, blank name, blank URL and insecure HTTP each showed the relevant localized validation. The `eaa044b96` build also passed IPTV source refresh, secure M3U import/removal, channel search/filter, group create/rename/delete, show/hide matching, channel-order navigation, and M3U/XMLTV export with file contents checked. On this same app-code baseline, settings search opened Subtitle Styling; QA exercised ASS Override and restored No, changed/restored font size, position, border size and background opacity, canceled text/border/background color changes, toggled margins, bold and italic and restored their initial states. Parental Controls content limits, PIN change, lock action and disabling were also exercised with controls left disabled. A follow-up isolated-Xvfb pass exercised Video Playback → Seek & Timing, Auto-Play & Skip, Music Playback, Behavior, Remember Player Changes, Prerolls and Advanced. This included skip-mode choices, timer and buffer fields, chapter and finish-time display, remembered audio/video behavior, motion presets and temporal filters, the MPV/GStreamer backend choice, hardware decoding, deinterlacing, experimental Dolby Vision and compatibility fallback; temporary values were restored. The preroll library picker reported no libraries because the test profile has no configured server, so preroll playback was not exercised. The launch log reports Pleazyng `v3.0.61+220`; the exploratory UI run used app code `eaa044b96`. Current product source `3ecb172e422631f100b6b3fdefac908475378f88` adds playback source-boundary changes in commits `235fc9d77` and `673667637`. Settings and form checks remain relevant, but playback source switching and output from the older Linux UI run do not qualify the current source; Linux playback remains open. Screenshots are under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-headless-current/`. A further audio and quality pass toggled Prefer original dialogue, Audio Passthrough, Dolby Digital 5.1 and Play Smaller Videos at Original Quality; exercised Original, Up to 5.1 and Stereo channel layouts plus the conditional Normalize Volume on Downmix and Center Channel Boost controls; entered 3 dB and restored 0 dB; raised Maximum Volume from 100 to 125 and restored 100; selected 1080p 20 Mbps default quality and 720p 4 Mbps remote quality, then restored Original and Same as default. The screenshot sequence is in the same evidence directory, ending at `qa-audio-start-values-restored.png`. All settings were restored. The same page’s Video Codecs dialog was exercised with AV1 unchecked and restored; HEVC stayed enabled and H.264 was marked always accepted. Music Quality, Cellular and Remote menus each selected a bitrate preset (320, 192 and 128 kbps respectively) and restored Original or Same as default. All three subtitle automation toggles were exercised and restored. Preferred subtitle language order saved `en,fr`, then Clear reset the saved order to empty; `en, es, ja` was the field hint. No server stream was configured, so playback output, subtitle selection and transcoding remain unqualified. General settings menus were exercised and restored: interface language, regional formats, metadata language, startup section and fullscreen. The legacy-link converter previewed, copied and pasted a valid URI; an unsupported route remained unopened. Global Search entered its server-unavailable retry state for a typed query, and voice search reported that no voice-capable device is available in Xvfb. Watch Together created a public relay room; Copy Code and Share Invite reported success, playback-control and room-lock toggles responded and were restored, and End Room closed the session. The invitation pasted back into the join form; rejoining the ended code showed “No room has that code,” and the task-created recent-room entry was removed. Profile switches for Show copies as one title and Share watched across copies were toggled and restored. Companion Remote start was attempted from the phone-remote dialog; this profile has no Plex sign-in, so the secure host connection failed with “Sign in to Plex first.” The host-server preference was restored off. Allow playback on this device exposed the away-from-home receiver form; enabling it without a relay address showed HTTPS-address validation and left it off. The Watch Together Relay settings dialog reset to the public default without adding a custom relay. No live Watch Together participant or synced playback was tested. These are targeted exploratory settings and flow checks, not exhaustive Linux UI qualification. Linux arm64 has no UI run |
| Windows x64 / arm64 | Portable/installer and ARM64 build forms | The x64 portable artifact rendered black and exited under Wine; that is not native Windows qualification. Workspace run `50576619380` passed native workspace-view compilation/window-lifetime checks on hosted Linux, Windows and macOS from source `4688208a45d48d82cfeedd1287c7c33cc31dd957`. Exact task-branch run `50625518627` also passed the production workspace-host and view-lifetime probe on all three hosted OSes. These runs do not launch Pleazyng or qualify desktop UI. No native Windows app interaction or ARM64 app interaction run is recorded |
| macOS universal | Universal DMG launch and app interaction | Exact task-branch workspace run `50625518627` passed native host compilation, initial frame and multi-window lifetime checks on hosted macOS. The probe is not the Pleazyng app; the universal DMG remains unlaunched and macOS app interaction is unqualified |
| Tizen / webOS | Build, packaging and platform-target tests exist; no full app interaction run is recorded here | The Tizen TV 10 x64 emulator is running on private Xvfb display `:94`, with SDB target `emulator-26101`. The current-source x64 tester TPK from run `50719207610` (source `f2a5d3b819183a76e165b3970d4b64276cc05588`, SHA-256 `9c6ba7ea461d1eab8167f4cd819cbb290df98b7be31374dae082fe1b0d1349b0`) transferred to the emulator, but installation failed with Tizen code `118, -12`: `Invalid certificate chain with certificate in signature.` This tester TPK is explicitly marked hardware-unqualified and requires recipient signing. No app UI interaction was reached; Tizen remains blocked on an emulator-trusted Samsung certificate. Display and install evidence are under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/tizen-emulator-evidence/` and `tizen-x64-50719207610/`. The `ares` webOS CLI is absent from PATH on this host, and LG SDK terms remain unaccepted; webOS interaction is unqualified |

### Active retests (2026-12-20)

- Exact-source Pixel Tablet retry `50643538684` uses source `85782979ce70c61d359b41c31e9d4a562f3eeef3`; its same-source QA APK build and emulator setup passed, and broad Android interaction coverage is active. This revision predates the playback-control helper fix now in `f68ef9738c706346206933241b02d8a8eed2a111`.
- Exact-source Pixel Fold run `50642519699` from source `85782979ce70c61d359b41c31e9d4a562f3eeef3` passed release-artifact verification, same-source APK build, posture, all nine core flows and both real-catalog flows. It failed the first UHD codec flow after selecting the audio track: the screenshot and hierarchy show `Hide playback controls`, but the shared flow waited for `Show playback controls`. Evidence is retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50642519699-fold-artifacts/`. The helper now accepts either visible control state and taps the player only when the controls are hidden; focused Maestro contracts pass. Dispatch run `50649892990` failed before checkout because the supplied source SHA `f68ef9738c706346206933241b02d8a8eed2a111` did not match the pushed commit `f68ef97383b4554002c6ef82223d14228ebd60dd`; no app interaction ran. The failure log is retained at `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50649892990-fold-failed.log`. Corrected full-SHA Fold run `50650228488` uses the verified pushed source `f68ef97383b4554002c6ef82223d14228ebd60dd` and is queued.
- iOS reuse run `50639645456` is pinned to product source `3ecb172e422631f100b6b3fdefac908475378f88` and reuses simulator app producer run `50629928627` attempt 1. It passed producer/artifact verification and iPhone authentication/server-choice. On iPad it reached the server form, but the Back tap left the form visible with the software keyboard open and the final sign-in assertion failed. Screenshot and Maestro/XCTest logs are retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50639645456-ios-artifacts/`. The flow now hides the keyboard and targets the page arrow relative to the form. Exact-product retest `50646427202` passed producer verification and iPhone authentication/server-choice, then failed on iPad while XCUITest timed out taking a screenshot during the initial sign-in visibility assertion. Recovered simulator screenshot and driver logs are retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50646427202-ios-artifacts/`; a fresh retry is required.

#### Earlier interaction run details (2026-12-19)

- Fold run `50525247261` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50525247261), source `c72cfb7183ffeac300f0a10da578f6a52c6722d3`) passed release APK posture checks and four initial app flows: authentication, Jellyfin onboarding, library details, and search. The playback flow then timed out waiting for `Pause` after playback controls auto-hid; the failure screenshot shows the controls hidden, and the later failure hierarchy shows the pause button once the overlay returned. `video_controls.dart` exposes an accessible “Show playback controls” action when hidden, so the flow now taps that action before asserting playback state. The full log and per-flow screenshots/hierarchies are retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50525247261*`; focused flow-contract tests pass, and a clean Fold rerun is required before counting this suite or the 14 settings destinations as qualified.
- Fold run `50497445603` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50497445603), source `b958a5f299c3109057126fba3828e4f3e84b4dac`) completed with failure after posture, core and real-catalog flows passed. The Web Dolby Vision EAC3 Atmos sample's tap at `(1599,116)` landed on the Cast sheet after first-frame controls appeared and shifted the row. Commit `c78a73ca2` reserves the Cast slot before the first frame and adds a widget regression asserting track-control geometry remains stable.
- Same-source Fold run `50504079791` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50504079791), source `13907b6bf2bb0e7c41f95fc772cb369ef02c79a8`) passed release APK posture checks, built the debug x86_64 interaction APK, and passed all nine core Maestro flows. The next suite's Docker fixture start returned 125 before the catalog flow began. Both fixtures were named from the port and same Python PID, so sequential suite startup reused a container name; the helper had hidden Docker's stderr. The failure evidence and interaction artifacts are retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50504079791-*`. Commit `0b39ed60f` adds a unique suffix and includes Docker stderr in startup failures; all 37 Maestro runner tests passed. Corrected Fold run `50510097359` and Pixel Tablet run `50510113653` are in progress on source `0b39ed60fc78daddadd1a27dabce6e41a4487505`, using the exact release APK SHA-256 `53313fac744b6f0f36b752a494d537e3384982796e8c86a27ba34389ac6d6415` for release checks.
- Runs `50510097359` ([Fold evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50510097359)) and `50510113653` ([Pixel Tablet evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50510113653)) failed during checkout because their `source_sha` input was the abbreviated ref `0b39ed60`; neither reached application tests. The tablet's always-run diagnostic step also could not find the checkout-only diagnostics script. Their full logs are retained as `run-50510097359.log` and `run-50510113653.log` in the task evidence directory. Fold run `50510577173` completed on the full source SHA `0b39ed60fc78daddadd1a27dabce6e41a4487505`; Pixel Tablet run `50510637290` completed separately. Their current outcomes and follow-up fixes are recorded below.
- Fold run `50510577173` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50510577173), source `0b39ed60fc78daddadd1a27dabce6e41a4487505`) passed release APK posture checks, all nine core Maestro flows, and both real Jellyfin catalog flows. In the media suite it passed the UHD Dolby Vision sample and failed the Web Dolby Vision EAC3 Atmos/SRT flow. Its screenshot shows “Chapters and bookmarks” after the flow requested audio/subtitle tracks; chapter metadata loaded after the first frame and inserted a button into the right-anchored toolbar, moving the track selector. The fix reserves the chapter button slot while chapter or seekability data is unresolved. A widget test verifies the selector geometry stays fixed when chapters arrive, and the Maestro flow now checks for the requested subtitle track and rejects the chapter sheet. The full failure log is `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50510577173-failed.log`; screenshots and hierarchy are under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50510577173-artifacts/`. The focused widget test passed on pinned Flutter 3.47.8. Corrected full Fold retest is pending.
- Pixel Tablet run `50510637290` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50510637290), source `0b39ed60fc78daddadd1a27dabce6e41a4487505`) installed the exact release APK and passed the authentication, onboarding, library, search, playback, downloads and profiles/settings flows. Logout setup then failed because `.maestro/flows/08_logout.yaml` repeated onboarding from an authenticated settings route and expected `Discover` immediately after sign-in; retained hierarchy and screenshot show the app on a media-detail route. The flow now reuses the signed-in state, returns to Discover with Back, and checks that Discover disappears after logout. Its evidence is retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50510637290-evidence`. Targeted Maestro contract and workflow tests passed; a full-source rerun is pending.
- Pixel Tablet run `50507740331` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50507740331), source `8a78356b64acd27e509f20b36c1e055cc2a69836`) was canceled while building its same-source APK, before app-level testing, after the shared Docker fixture restart failure was confirmed in the Fold lane. Its corrected replacement is `50510113653`.
- Automotive run `50494958116` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50494958116), source `f50908f75e473290e41727e63ef51de478c6a72c`) passed artifact verification, emulator preflight, media-source selection and service binding. It then failed because the helper guessed the activity component from the app ID. Commit `b958a5f29` captures and launches the manifest-resolved component. Replacement run `50497464762` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50497464762), source `b958a5f299c3109057126fba3828e4f3e84b4dac`) passed all 12 emulator/service checks, selected Pleazyng in the system media host, verified its service binding, and completed the parked setup Maestro flow: open Jellyfin setup, assert “Find server,” return to Plex sign-in. It used the same `android-apk` SHA-256 `53313fac744b6f0f36b752a494d537e3384982796e8c86a27ba34389ac6d6415`; the ARM64 matrix lane was skipped.
- iOS and iPadOS run `50489202958` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50489202958)) completed successfully on iPhone 17 Pro and 13-inch iPad simulators. It passed only fresh-install authentication and server-choice interactions, not full iOS/iPadOS coverage.
- Fire TV run `50481442123` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50481442123)) passed signed-package install, Leanback launch, D-pad navigation and the covered settings flow on an x86_64 emulator. Physical Fire TV and full feature coverage remain open.
- iOS run `50553187364` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50553187364), workflow source `6750232439f3786c026ad3168a7ac42e836254d7`) reused the verified simulator app from producer run `50543543944` and passed the iPhone authentication/server-choice flow. The hosted iPad driver took several minutes to read accessibility snapshots; the Maestro trace records the setup and return-to-sign-in assertions completing after the 10-minute GitHub Actions step had expired, so this is not counted as an iPad pass. Logs and simulator screenshots are retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50553187364*`. Commit `ac65fc74c69a6c9d4b17d0b3ee974e01994f66d9` raises only the iPad flow step to 20 minutes and adds a workflow regression assertion; the focused workflow test and full commit hooks passed. Run `50558327449` supplied the workflow commit as `source_sha`, so the producer guard correctly rejected its different app source before download or launch; its log is retained as `run-50558327449.log`. Corrected run `50558791719` uses the producer receipt's exact product source `fe9b3ec3fde81ec2b88897569fba385341da5f41` from verified run `50543543944` and is in progress on the updated workflow. Run `50555824175` was canceled after its iPhone pass when it reached the old iPad configuration. Earlier dispatch `50558176458` used a mistyped source SHA and also failed producer validation before app download or launch; its log is retained as `run-50558176458.log`.
- Automotive run `50555745765` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50555745765), QA source `98871fbc28a9789324b0e1b002fb80045a011da8`) passed all 12 Automotive emulator/service checks and the parked setup Maestro flow on both the exact selected release music APK and a same-source QA APK. The release APK SHA-256 is `53313fac744b6f0f36b752a494d537e3384982796e8c86a27ba34389ac6d6415`; the QA APK SHA-256 is `c51cc75d360b47762ec17254269b57b9d8686588b3d381cf90e8370c3f6f45c6`. Evidence is retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50555745765*`. This does not qualify an OEM head unit or Amazon ARM64 Automotive package.
- Fire Tablet run `50556664292` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50556664292)) verified the signed package and provenance receipt, then waited 15 minutes for the ARM64 emulator to boot on a hosted ARM64 Mac with TCG and no KVM/HVF. It did not boot and the APK was never installed, so this is a runner-capability blocker rather than an application pass or failure. Logs and emulator output are under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50556664292*`; no compatible accelerated runner is currently established.

### Exact-source retest history (2026-12-20)

- iOS/iPadOS run `50622403677` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50622403677)) passed the iPhone flow, then installed and launched the app on the iPad before Maestro failed to start its XCTest driver. The error explicitly reported `iOS driver not ready in time` with a 300-second startup limit; the retained screenshot shows Pleazyng on its sign-in screen. This run reused a simulator app from producer `50606391750` (product source `431bedda97815931b53c2c7408bbdeb873ce08c9`), so it does not qualify the current product source. The iPad lane now allows 900 seconds for driver startup and 35 minutes for interaction. Logs and simulator evidence are retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50622403677-ios-retry-*`; exact-source simulator app retry `50629928627` is now in progress.
- Exact-source iOS build run `50627752655` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50627752655)) failed before compilation. The source app checkout was `3ecb172e422631f100b6b3fdefac908475378f88`, while the Apple reliability action tried to create its suite worktree from dispatcher commit `e7c1052229daf3e34d491ef93b6a25704ff290ab`, which was not present in that checkout (`fatal: invalid reference`). No app artifact or simulator interaction was produced. The workflow now passes `inputs.source_sha` as the action's `candidate-source-sha`; exact-source retry `50629928627` is in progress. Failure log: `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50627752655-ios-source-failed.log`.
- Fold run `50621186480` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50621186480), source `3ecb172e422631f100b6b3fdefac908475378f88`) passed posture, core and real-catalog interactions, then failed when Maestro tried to reopen Audio & Subtitles after selecting an audio track. The track sheet had closed and the player was showing its full-screen “Show playback controls” target, but the helper had checked that target once before it appeared and skipped the tap. The helper now waits up to 15 seconds for that target before tapping. The failure log and full flow evidence are retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50621186480-fold-*`.
- Pixel Tablet run `50626713409` was canceled while building its same-source APK because it used the confirmed failing track-flow helper from workflow revision `1d82bd90c`; it had not reached app interaction. Corrected-source rerun `50629122514` is in progress. Earlier Pixel run `50620608424` passed authentication, onboarding, library, search, playback and downloads, then lost the hosted emulator's ADB device during the Subtitle Styling settings flow; no app fatal exception was captured. Its log and emulator evidence are retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50620608424-tablet-*`.
- Legacy Android API 28 run `50624700896` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50624700896)) passed release-APK install/launch and `.maestro/flows/05_playback.yaml` on the hosted API 28 x86_64 emulator. The exact-source interaction APK hash is `33b9853cac04d4a93fca9cc5c7d9be4ddd42e7c9b9bcf2de6c76687291fdf6e2`; the selected release APK hash is `a8eeff3b6264202883318ea2017ee6c42ce4beb891613ac628bf0382aa9f2770`. Evidence is retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50624700896-api28-artifacts/`.
- Exact-source Fire TV rerun `50624121402` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50624121402)) passed the signed Fire TV APK install, Leanback launch and D-pad navigation on Android 16 x86_64. All 132 commands in the settings navigation flow completed. The emulator APK SHA-256 is `776f3737969979fe98853f298f8f560182c05d3677e0613094adb92640fb5f71`. Full APK, logs, screenshots and Maestro evidence are retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50624121402-firetv-artifacts/`.
- Corrected-source Fold rerun `50629122716` is in progress with the helper that waits up to 15 seconds for hidden playback controls. Corrected-source universal Pixel Tablet rerun `50629122514` is also in progress on the same app source `3ecb172e422631f100b6b3fdefac908475378f88`.
- Tizen x64 run `50614831304` reached native dependency compilation and failed because Samsung GCC 9.2 promoted `-Wmaybe-uninitialized` on disengaged `std::optional<std::array<...>>` returns in the AV1 config parser to an error. Commit `f6bd399b5` uses explicit `std::nullopt`; the focused AV1 parser test and all 45 Tizen Python package tests passed. Public-runner run `50617425925` then built a 71.8 MB x64 tester TPK with SHA-256 `567303b9b73c552ca8721482f4872a8be4284c31b21085489d66d8f90cd272ed`. Evidence is retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50617425925-tizen-x64-artifacts/`. This is package qualification only, not Tizen TV UI or hardware qualification.
- Fold run `50614917340` (source `3b44f9ffb9fab9a8f81f7a57f63fe05039594292`) failed in the UHD Dolby Vision TrueHD/PGS track flow after playback controls auto-hidden. Commit `3ecb172e422631f100b6b3fdefac908475378f88` adds a conditional reveal helper to both codec track-switch flows. Exact-source Fold rerun `50621186480` then failed when playback controls auto-hidden; the corrected helper is under test in run `50629122716`. Universal Pixel Tablet run `50620608424` passed through downloads before its hosted emulator disappeared during settings; run `50629122514` is the corrected-source retry.
- iOS run `50614844513` failed after its Jellyfin button tap left the simulator on the sign-in screen; screenshots and XCTest logs are retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50614844513-ios-artifacts/`. Commit `2b50b2f5c` wraps that route transition in one bounded retry. Corrected iPhone/iPad run `50618239782` reused the verified simulator app from producer run `50606391750` (app source `431bedda97815931b53c2c7408bbdeb873ce08c9`); iPhone authentication/server-choice passed. The iPad flow timed out after 20 minutes when Maestro's XCTest driver returned `Request for viewHierarchy failed, code: 500`; the final screenshot remained on the sign-in screen. This is unresolved simulator-driver evidence, not an app interaction pass or a confirmed app defect. Logs and screenshots are retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50618239782-ios-failed.log` and `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50618239782-ios-artifacts/`. Fresh hosted retry `50622403677` reused the same verified simulator app from source `431bedda97815931b53c2c7408bbdeb873ce08c9` and failed when the iPad XCTest driver did not start; exact-source app build `50629928627` is in progress. These iOS assertions cover fresh-install authentication and server choice only.
- Corrected-source qualification from `62d1803245527fb478f3a879199cd093d5b3c667` was dispatched on five lanes: Fold `50587961142`, universal Pixel Tablet `50587968376`, iPhone/iPad `50588098670`, Fire TV `50588112397`, and universal Android Automotive `50588119253`. Automotive and Fire TV completed successfully. Automotive passed 12 release APK service/emulator checks, 11 same-source APK checks, and parked setup on both APKs. Fire TV passed signed-release and QA APK emulator/D-pad checks and its settings navigation flow (132 completed commands, 1 optional skipped check). Fold and universal Pixel Tablet failed in the codec track-switch flow; iPhone/iPad built and logged the visible assertions, then timed out in Maestro/XCUITest static-screen inspection. The replacement-file load barrier and longer track-flow waits are covered by focused tests and need fresh exact-source platform runs. Each Android lane uses release run `50372806088` for package/posture validation and an interaction APK built from the exact source; iOS builds its simulator app from that same commit.
- Runs `50597878066`, `50597880232` and `50597882322` were dispatched with the abbreviated `235fc9d77` source input and failed during checkout before app build; they did not test Pleazyng. Their logs are retained as `run-<id>-failed.log` in the QA evidence directory. Corrected runs `50598107136`, `50598109378` and `50598111435` use the full source SHA `235fc9d777515280e3d7a9d0d1f77a054ded91ba` and are in progress.
- Fold run `50567656382` and universal Pixel Tablet run `50567656415` used the exact release APK from run `50372806088` for package smoke and built a same-source QA APK from `efa62f20097129d75e30497b2b062d0e9d0a59cc`. Both passed their build/install setup and the authentication, Jellyfin onboarding, library details, search, playback, downloads and Android Back journeys. Both stopped in `Manage profiles and open settings` because the flow returned from the Games connection list to the Games screen and checked for Connectors one Back too early. The failure screenshots and hierarchy are in their downloaded artifacts. `.maestro/subflows/settings_deep_checks.yaml` now asserts the Games screen, returns once more to Connectors and waits for the heading; the focused Maestro contract suite passes. A new exact-source Fold and Pixel Tablet run is required before counting these full suites as passed.
- Fold run `50582416715` and universal Pixel Tablet run `50582423243` reused source `5afe62144e99b1f38ac2ff72d344d1ce582663e5`. The Fold run passed seven interactions through profile/settings, then the logout flow backed out six times and ended at the Android launcher; the retained screenshot is `run-50582416715-artifacts/pleazyng/pleazyng/build/maestro/diagnostics/2026-12-20_052259/Logout returns to authentication/screenshots/step-018-assertCondition-Discover.png`. The Pixel Tablet run failed onboarding after keyboard Enter submitted the form and the next tap targeted a disabled Sign in button; its screenshot is `run-50582423243-artifacts/pleazyng/pleazyng/build/maestro/diagnostics/2026-12-20_052415/Jellyfin onboarding reaches Home/screenshots/step-030-assertCondition-Discover.png`. The correction hides the keyboard and taps Sign in once. The settings flow now returns to Home before logout, and logout performs no unbounded Back recovery. Focused Maestro contract tests pass; a fresh full-suite run from the corrected immutable source is pending.
- iOS run `50558791719` selected exact app source `fe9b3ec3fde81ec2b88897569fba385341da5f41` but failed on the iPad immediately after tapping `Connect to Jellyfin`, before it found `Add Jellyfin server`. Its clean retry, run `50561761116`, passed the complete authentication/server-choice flow on both iPhone and iPad using the same source app. This qualifies only those entry surfaces for that source. The latest run `50567656403` reused the older release app, so it is not an exact-source test of this branch.
- iPhone/iPad run `50567656403` used the verified simulator app from release run `50372806088`, whose product source is `0c8dbb685fafe6cb6af65e152f853143391c1ec7`; it did not build the current interaction branch's app. iPhone authentication/server-choice passed. The iPad simulator became unreachable during the first sign-in hierarchy check, after about six minutes in Maestro. The simulator screenshots, XCTest runner logs and app logs are retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50567656403-artifacts/`.
- Exact-source iOS run `50574838235` stopped before app compilation because `setup-flutter-apple` could not find Xcode 27.1 on the hosted `macos-26` image; the same workflow also requested the device-and-simulator Duo SDK even though this job builds a simulator app. The failure log is retained as `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50574838235-ios-failed.log`. Commit `065bc41b7` pins the source-build job to installed Xcode 26.5 and leaves the Duo SDK/archive gate in the release workflow. The exact-source replacement `50576613541` completed successfully for iPhone and iPad authentication and server-choice; no other iOS controls are covered.
- Desktop workspace run `50574578362` passed Linux and macOS production-host compile/window-lifetime jobs. Windows stopped during Flutter setup because `unzip` was missing, before application compilation; its failure log is retained as `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50574578362-desktop-failed.log`. Commit `4688208a4` routes Windows through Pleazyng's setup action with archive extraction support. Replacement run `50576619380` passed its Linux, Windows and macOS host compile/window-lifetime jobs from exact workflow source `4688208a45d48d82cfeedd1287c7c33cc31dd957`. This workflow checks native desktop workspace-view host lifetime; it does not launch the full app or qualify desktop UI.
- The first three dispatches at `50567386432` (Fold), `50567386490` (Pixel Tablet), and `50567386588` (iOS) failed during source-reference or producer preflight, before product interaction. Their diagnostic files are retained under the QA root. They were corrected by sending the full source SHA and selecting the exact release producer. These orchestration-input failures are not app findings.
- Pixel Tablet run `50643538684` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50643538684), source `85782979ce70c61d359b41c31e9d4a562f3eeef3`) verified and installed the exact x86_64 release APK, built its same-source interaction APK, and passed posture plus authentication, onboarding, catalog, playback and downloads flows. The settings journey stopped at `mpv.conf`. Its retained screenshot and hierarchy show Settings Search still open with a one-letter query and the software keyboard covering results; no app route opened. The flow now clears retained search text and hides the keyboard before each of its 14 settings destination checks. All 9 Maestro flow contract tests pass; a fresh exact-source Tablet run is required.
- Corrected-source Fold run `50650228488` selected source `f68ef97383b4554002c6ef82223d14228ebd60dd`, passed posture, the nine core flows, both real-catalog flows and the first UHD sample's track-panel checks, then failed after selecting the audio track. The player closed the sheet, while the shared flow revealed controls but waited for the sheet to reopen without tapping Audio & Subtitles. The screenshot and hierarchy are retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50650228488-fold-artifacts/`; the failed log is `run-50650228488-fold-failed.log`. The flow now explicitly reopens the panel after each track selection and checks both steps in its contract test. Corrected-source retest `50656650762` passed posture, all nine core flows, and both catalog flows, then failed the UHD codec flow because the app's accessibility tree exposed the Audio & Subtitles heading merged with section labels. The captured screenshot shows the sheet open and the selected audio track visible. The flow now waits for that selected track after reopening; exact-source retest is pending.
- iOS reuse run `50646427202` failed on iPad during XCUITest screenshot capture, after its iPhone authentication/server-choice flow passed. This is a simulator driver failure, not evidence of an app-screen regression. One fresh iPad retry remains required.
- The Settings Search reset and keyboard-dismissal correction is pushed in `5a0a9e17b2e2dd3cb5e0d35ee89f1452f0461d11`; `git diff 3ecb172e422631f100b6b3fdefac908475378f88..5a0a9e17b2e2dd3cb5e0d35ee89f1452f0461d11 -- lib` is empty, so the QA APK and simulator app still exercise the same product code as the selected release source.
- Universal Pixel Tablet run `50652189214` used QA source `5a0a9e17b2e2dd3cb5e0d35ee89f1452f0461d11`; after the Fold run confirmed the same shared codec-flow defect, it was canceled while creating the Pixel Tablet emulator, before app interaction. Corrected-source retest `50656650661` passed posture, all nine core flows, and both catalog flows, then failed the first UHD sample's pause assertion: Maestro took 24 seconds to tap Pause and another 10 seconds to find Play, by which time the 30-second E2E control timer had hidden the controls. The device log records the player as paused. The Maestro-only control visibility window is now 90 seconds, with a focused timer regression check; exact-source retest is pending.
- iOS dispatch `50652205719` failed at checkpoint verification because the QA workflow SHA was passed as the product-artifact SHA. The receipt correctly identifies product source `3ecb172e422631f100b6b3fdefac908475378f88`; no app interaction ran. Its log and 584-byte checkpoint evidence are retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50652205719-ios-*`. Corrected run `50652455167` verified the same product source via producer `50629928627` attempt 1 and passed iPhone authentication/server choice. The 13-inch iPad simulator installed and launched the same app, but Maestro's iPad step hit its 35-minute timeout. The XCTest driver log reports `testHttpServer` failed while getting device orientation; it then restarted and reported zero tests. The captured iPad failure screenshot remains on the sign-in screen, so no iPad app interaction completed. The full 106 MiB diagnostic/evidence artifact is retained at `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50652455167-ios-artifacts/`. A second dispatch `50661453641` mistakenly supplied workflow SHA `53ba0d2344f1731b46b315e3264150003e0d3aee` as the product-app SHA and failed checkpoint preflight without launching the app; its failed log and 584-byte evidence artifact are retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50661453641-ios-*`. Corrected retry `50661719268` uses workflow source `53ba0d2344f1731b46b315e3264150003e0d3aee`, product source `3ecb172e422631f100b6b3fdefac908475378f88`, and producer `50629928627` attempt 1; iPhone authentication/server-choice passed and the iPad authentication/server-choice flow is in progress.
- The Maestro flow-contract suite passed all ten tests after adding coverage for the 90-second E2E visibility window. The focused `PLEZY_MAESTRO_E2E` widget check also passed: touch playback controls remain visible for the slow-read window, then hide. Fold `50665996760`, Pixel Tablet `50666007715`, Fire TV `50666329661`, API 28 `50666340818`, and Automotive `50666352471` were canceled before their full interaction suites completed. Inspection found their 90-second E2E controls would conflict with the track-choice regression's 45-second wait for auto-hide. The regression now allows 120 seconds and still checks the selection after the 30-second automatic pass. A new exact-source matrix run is required from this correction. Desktop workspace-view run `50666382932` passed Linux, Windows and macOS native jobs. iOS retry `50661719268` remains in progress on the iPad simulator after its iPhone authentication/server-choice flow passed.

### Earlier hosted retry history (2026-12-19)

The notes below preserve what each attempt showed at the time. Later outcomes and replacements are recorded in the current status table above.

- Fold run `50457219902` installed the release APK and passed seven of eight core flows. The remaining settings flow exposed combined connector-card accessibility labels: cards are announced as status, description, action, then title. The assertions now match the title after its action, including WebDAV / Nextcloud, Audiobookshelf, Podcasts, trackers, Games and Stremio add-ons; a fresh run is required.
- Fire TV run `50457222348` verified and installed the signed release package, passed Leanback/D-pad setup and entered the HTTP consent/password fallback flow. On the password form, Down focused the right-hand Use Quick Connect action; Left selects Connect. The TV flow now verifies both focus states and requires a rerun.
- Tablet run `50457224671` verified the signed artifact and receipt but the ARM64 emulator did not boot under TCG on the hosted ARM64 macOS runner, which has no HVF/KVM acceleration. The app was not installed.
- Automotive run `50457226851` verified both universal and Amazon artifact receipts, but the ARM64 emulator timed out before install under the same no-acceleration condition. After the Amazon variant failed, the still-running universal matrix job was canceled under the repository's fail-fast rule.
- Fold run `50489256831` completed after passing posture, setup and the core plus real-catalog flows; it failed during a codec-sample track assertion. A later run exposed the row-layout race documented above.
- iOS run `50489202958` completed successfully for its iPhone and iPad authentication/server-choice flows. The bounded diagnostic step was present for both devices.
- Automotive run `50490674201` selected the universal x86_64 variant and completed unsuccessfully. The replacement `50497464762` passed the universal emulator/service and parked-setup checks; the Amazon ARM variant remains unavailable.
- The live JIT capacity check found no available private ARM virtualization worker, so the Fire Tablet and Amazon Automotive ARM64 emulator lanes remain blocked. Compatible hosted x86_64 work continues independently.

The release matrix is based on the required platforms in
`docs/maintainers/capability-manifest.json`. Additional store/device forms
such as Android Automotive, Fire tablets and Amazon Vega need their own explicit
rows and evidence as their available emulators and app variants are audited.

## Android release milestone

`.github/workflows/foldable-android.yml` downloads `android-apk` from the exact
release workflow run passed as `release_run`, boots a hosted Pixel Fold AVD and
installs that release APK for posture smoke. When `source_sha` is supplied, it
also builds an interaction-test APK from that exact checkout and runs the
automatic Maestro `android-15` recipes and two destructive profile flows on
the disposable emulator. The flow suite uses the repository's deterministic,
fixture-backed Jellyfin server. Maestro 2.14.0 is checksum-pinned, every ADB
and Maestro command selects `emulator-5554`, failed recipes stop the group
immediately, and logs/screenshots plus both APK digests are retained as a
seven-day Actions artifact.

The first hosted attempt (run `50417566738`, source `6d01e24c6bcb67473566de2afbe8f6e29867f405`, APK SHA-256 `a8eeff3b6264202883318ea2017ee6c42ce4beb891613ac628bf0382aa9f2770`) did not reach Pleazyng. Android's package-manager service returned `Broken pipe` during streamed install, and the emulator crash buffer showed the Android system had died. The runner now uses a non-streamed install, explicit emulator memory/CPU limits and a package-manager readiness check, while retaining host and device diagnostics for the next attempt.

The corrected boot run (`50420093905`, [Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50420093905), QA workflow source `e3b7a19da0ffe4bd6972bf842a829f3fee534dd3`) installed the same release APK successfully and passed all four Fold posture checks. The fixture-backed service also started. Seven Maestro flows passed; `Manage profiles and open settings` stopped at the Player assertion because technical playback controls are inside the collapsed Advanced section at the bottom of Video Playback settings. The first flow correction added a scroll and tap for Advanced before asserting Player, but it had not yet run on an emulator.

Run `50423401848` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50423401848), QA workflow source `0244c64d1b839882c0d4b75d21dc5d9dbf192374`) repeated the successful install, posture checks and fixture setup, then again stopped in `Manage profiles and open settings`. Its retained screenshot shows the flow had scrolled into the Gestures group, with further settings below the viewport; Maestro's 20-second `scrollUntilVisible` timeout expired before it reached Advanced. The scroll now has a 60-second timeout and higher speed. The workflow must pass before this Android build form is qualified.

Run `50426758989` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50426758989), QA workflow source `e85ee7a44`) passed install, all Fold postures, fixture setup and seven of eight interaction flows. The remaining settings flow reached Advanced and Player controls, then searched for Subtitle Styling by swiping farther down the page even though that group is earlier. The flow now swipes down to reach Subtitle Styling, then up to reach Seek & Timing; a fresh Fold run is required before qualification.

The first Fire TV run (`50424710590`, [Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50424710590), QA workflow source `82a99548e00a9ea83401654d0d2c68a1310b0282`) verified both signed APK receipts, prepared the fixture-backed server, installed the Android TV image and launched Pleazyng. The TV layout names the parent choice “Jellyfin or Emby,” so the flow was updated to select that row. Run `50427650262` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50427650262), QA workflow source `956a1d91d`) confirmed the row opens a “Which kind of server?” dialog. Run `50431396803` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50431396803), QA workflow source `91db7bfb0`) confirmed the dialog's Jellyfin button is exposed as `Connect to Jellyfin\nConnect to Jellyfin`; Maestro's exact-text selector did not match it. The TV subflow now uses a prefix selector for that accessibility label; a fresh Fire TV run is required.

Run `50433370898` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50433370898)) verified the package receipts, installed the Fire TV emulator build, passed the D-pad smoke and opened the Jellyfin server form. The form exposes its address control as `Server address`, not the phone UI's `Server URLs`, so the flow stopped at that selector. The TV subflow now uses the observed label. The run's remaining Fold job was canceled after inspecting this failure, as required by the fail-fast policy; the iOS run `50433373418` is independent and continues.

Run `50434861955` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50434861955)) confirmed the TV form's inline address, username, password and Connect controls. The fields are backed by an in-app remote keyboard with Next field and Done actions. Run `50436680015` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50436680015)) passed signed package verification, install, Leanback launch and D-pad smoke, then failed at Jellyfin onboarding. Its retained screenshot and accessibility hierarchy show `http://127.0.0.1:18096maestro` in the address field with “No reachable Jellyfin server was found”; the flow's Done-then-tap-field sequence did not preserve the address while filling credentials. The flow now uses Next field to advance from address to username to password and checks the exact fixture address before Connect. A fresh Fire TV run is required.

Fold run `50434868151` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50434868151)) passed the APK install, Fold posture smoke, fixture setup and seven core UI flows. Its settings flow failed when it tried to reach `Subtitle Styling` with a downward scroll from the Advanced section. `PlaybackSettingsScreen` places Subtitle Styling before Advanced, and the retained Maestro log shows that `direction: DOWN` produces an upward swipe toward later content. The flow now scrolls up to Subtitle Styling and then down to Seek & Timing.

Fresh Fold run `50437384343` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50437384343)) installed the release APK, passed the closed/open/tabletop/reopen posture checks and fixture setup, and passed six of eight core UI flows. `Manage profiles and open settings` reached the Services tile, which opened a screen titled `Connectors`; its outdated assertion for a `Services` title stopped the run before destructive profile regressions, following fail-fast policy. The flow now exercises the actual grid: category visibility and filtering for media servers, files, reading/audio, tracking/requests, games and cloud streaming, then opens Service settings and checks its relay and linked-catalog entries.

Run `50440527445` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50440527445)) again passed all four Pixel Fold posture checks and built the Jellyfin fixture. The Fire TV lane passed signed-package verification, install, Leanback launch and D-pad smoke, but failed the settings/onboarding flow when Maestro typed both credentials into the still-focused address field. The retained screenshot shows `http://127.0.0.1:18096maestromaestro`, while the user-name and password controls remain empty. The `Next field` action updates the custom keyboard's editing field; the flow now explicitly focuses each visible target before using Maestro's physical text input. Under fail-fast policy, the independent Fold job was canceled while its Android UI flows were running. A fresh run is required for both corrected flows.

Run `50443421933` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50443421933)) again passed signed package verification, install, Leanback launch and D-pad smoke. Its retained screenshot/hierarchy shows the user-name tap matched the keyboard heading (`User name`) instead of the input field, leaving focus on the address and the user-name control empty. The flow now matches the full field accessibility label including its placeholder before typing; the independent Fold job was canceled after this required Fire TV job failed, and the corrected flow still needs a fresh run.

Run `50445799615` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50445799615)) repeated package verification, install, Leanback launch and D-pad smoke. The full-label tap still left Android's first text-input connection active, and Maestro hardware text input continued appending to the server address. The TV keyboard's Next field action switches its own field controller, so the flow now enters the user name and password with visible on-screen key taps rather than hardware `inputText`; the new path still needs a clean emulator run.

This milestone executes 29 user-flow cases: ten core flows, two catalog flows,
six media flows, nine selected interaction/recovery regressions and two
profile lifecycle regressions. Several flows exercise multiple controls; this
count is not a count of every button or menu in the product.

The Android settings subflow now opens each of the 14 non-primary destinations
in the settings search catalog and checks the resulting page heading. This adds
route-reachability coverage; it does not exercise every setting or control on
those pages. The updated flow has static contract coverage, and its next
emulator run is required before recording an interaction pass.

## iOS simulator interaction lane

The manual `ios` target in `.github/workflows/foldable-android.yml` calls
`.github/workflows/ios-interactive-qa.yml` on a GitHub-hosted macOS 26 runner.
It verifies the selected successful release run, the iOS simulator-app
producer job, and the app artifact receipt before installing that exact app on
an iPhone 17 Pro / iOS 26.5 simulator and a hosted 13-inch iPad simulator. It
runs the fresh-install authentication and server-choice flow on both device
profiles and retains per-device Maestro output, simulator screenshots, app
identity and app logs. This simulator app is not the signed device IPA, and
these initial flows do not qualify the rest of the app or native Apple hardware.

## Amazon Fire Tablet interaction lane

The manual `tablet` target calls
`.github/workflows/android-tablet-interactive-qa.yml` on a GitHub-hosted ARM64
macOS runner. It downloads the signed tablet APK and provenance receipt from
the selected release run, verifies the package profile/signature/JNI policy,
boots an ARM64 Pixel Tablet API 36 emulator, installs that exact APK and runs
the fresh-install authentication/server-choice Maestro flow. Run
`50681249494` used the signed artifact from release run `50372806088` and
timed out before Android boot completed; it did not install or launch the app.
The uploaded emulator evidence is retained locally under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50681249494-fire-tablet/`.
The workflow now accepts an exact source SHA and builds an ARM64 interaction
APK alongside the signed release APK. It uses the API 36 ARM64 default image
without Google Play services, then runs the auth/server-choice flow against
both packages. Exact-source run
[`50685730296`](https://github.com/snapetech-org/pleazyng/actions/runs/50685730296)
verified the signed APK and receipt, then failed in `stageMilkRustRuntime`
before emulator setup: `build_runtime.py` hardcoded the Linux NDK prebuilt path
on the hosted macOS ARM64 runner. No tablet app was installed. Its full workflow
log and 502-byte artifact are retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50685730296-fire-tablet/`.
The MilkRust builder now selects the host-specific NDK path; its focused tests
pass. Exact-source run
[`50691448330`](https://github.com/snapetech-org/pleazyng/actions/runs/50691448330)
from corrected commit `6519fc30ae67136ee45d1dd2c53c8acc4ec730be` is in
progress. Later exact-source run
[`50789538294`](https://github.com/snapetech-org/pleazyng/actions/runs/50789538294)
verified the release APK and receipt, then attempted the API 36 ARM64 image
using TCG software CPU emulation because hosted macOS ARM64 did not expose
HVF. ADB saw the emulator, but Android did not report `sys.boot_completed`
within the full 900-second deadline. The app was not installed. The complete
emulator log, hashes and diagnostics are retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50789538294-fire-tablet-artifact/`.
The shared JIT runner admission map contains no route for this QA workflow;
do not dispatch it to private ARM capacity until the workflow selector and
broker admission are coordinated. Amazon store services and physical Fire
Tablet behavior remain unqualified.

## Universal Android Pixel Tablet interaction lane

The `tablet-universal` target calls
`.github/workflows/android-universal-tablet-interactive-qa.yml` on a hosted
Ubuntu x86_64 runner with KVM. It installs the exact x86_64 release APK and
passes the authentication/server-choice flow, then builds a debug interaction
APK from the selected source SHA and runs the Android 15 Maestro and profile
regression groups at Pixel Tablet dimensions. This exercises the universal
Android tablet form factor; it does not qualify the signed Fire Tablet package
or Amazon-specific services. A passing run on this workflow revision is
required before recording a pass.

## Android Automotive media interaction lane

The manual `automotive` target calls
`.github/workflows/android-automotive-interactive-qa.yml`. Run
`50681249727` passed the universal x86_64 release APK and same-source APK on a
hosted Ubuntu x86_64 runner with KVM and an Android Automotive API 36.1
emulator. It verified Automotive media service discovery, selected Pleazyng
through the system media-source selector, checked service binding before
opening the manifest-resolved parked setup Activity, and passed the Maestro
Jellyfin setup navigation flow. The dispatcher now exposes an Amazon-only
Automotive target and builds a same-source ARM64 interaction APK for it. Its
first ARM64 run
[`50688488630`](https://github.com/snapetech-org/pleazyng/actions/runs/50688488630)
was canceled while building that APK after the Fire Tablet run confirmed the
same macOS NDK host-path defect. It did not reach Automotive interaction. The
Google Play Automotive AAB, physical vehicles and Android Auto projection
still need separate qualification. Corrected exact-source Amazon ARM64 run
[`50691451348`](https://github.com/snapetech-org/pleazyng/actions/runs/50691451348)
from commit `6519fc30ae67136ee45d1dd2c53c8acc4ec730be` is queued.

Release run `50372806088` ([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50372806088)) successfully launched the simulator app on the hosted iPhone 17 Pro / iOS 26.5 runner. The first interactive attempt (`50430386560`) verified the release and app checkpoints and installed the simulator app. Its retained `commands.json` records every authentication/server-choice flow assertion as completed, ending back at the Plex sign-in screen, but the workflow was canceled before Maestro reported a final success. Per Maestro's CLI documentation, the `--device` global option is now placed before the `test` subcommand; the corrected run must finish successfully before the iOS simulator lane is qualified.

The clean rerun (`50433373418`, [Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/50433373418)) passed. It verified the same-run app producer and artifact checkpoint, selected the hosted iOS 26.5 runtime, installed the simulator app, and completed all required authentication and server-choice assertions. The retained `commands.json` records 14 completed commands and one warning for an optional Wait splash control; the flow ended at the Plex sign-in screen. This is a narrow iPhone authentication-surface result, not full iOS coverage.

## Feature-surface backlog

| Feature area | Existing interaction evidence | Remaining audit work |
| --- | --- | --- |
| Authentication and profiles | Onboarding, login choices, logout, profile management, profile isolation and teardown | OAuth/SSO providers, PINs, invitations, edge cases and persisted settings across all app variants |
| Discovery, libraries and search | Home catalog, library details, search result and imported media catalog | All filters, sort modes, views, library operations, paging, empty/error states and navigation entry points |
| Video playback | Start/exit playback, codec samples, track choice, failure recovery, next episode and TV keys | Every control/menu, seek gestures, quality/version selection, subtitles/AI, chapters, PiP, multiview, DV/FEL fallback and platform-specific outputs |
| Downloads and offline | Empty state and download/playback through an offline server proxy | Queue management, cancellation, storage failures, expiration, more content types and every offline navigation route |
| Music and podcasts | Music browsing and grouping survives reloads | Playback queue, metadata, grouping/sort variants, podcasts and background controls |
| Live TV, requests and games | Widget/unit tests and separate package/native lanes exist | Deterministic service fixtures plus actual navigation and primary workflows on supported platform forms |
| Books, comics and readers | Browser reader-engine tests exist | App launch, catalog/open/navigation/zoom/bookmarks/download and platform-specific input flows |
| Settings, integrations and account tools | Settings entry, selected settings, language switching and sheet dismissal | Every settings page/control, service connection flows, integrations, payment/store and device-specific settings |
| TV and remote interaction | Focus, key handling and TV settings flows | Real Android TV / tvOS and vendor-device runs; verify all overlays, scrolling and focus restoration |
| Responsive layouts | Pixel Fold posture smoke | Tablet, automotive, desktop scaling, rotation, split screen and safe-area interaction matrix |

## Evidence and completion rules

For each run, record the source SHA, workflow/run URL, artifact identity, device
or simulator profile, suite names, result and retained evidence. Keep emulator,
simulator, physical-device and service-backed evidence distinct. A missing
emulator, proprietary SDK or real account is a blocker for that lane, not a
passing result.

Update this ledger as new flows and platform lanes are added. Mark the goal
complete only after the screen/control inventory has been reviewed against the
implemented routes and settings pages, every applicable lane is either passing
or specifically blocked with evidence, and remaining release-required platforms
are not silently omitted.

## Current execution — 2026-12-20

### Linux desktop manual headless pass

At source `9c1ecea947f4f580cd5f46de1a13a3251ec6dc7d`, the Linux x64 release
application launched under a task-private Xvfb and DBus session with isolated
data/config directories. The binary SHA-256 is
`3ee3bd7cdd327b9323f1a109ebace1e4dea0eb3a3c266f52ccd7f3ed4016153e`. The app
opened fresh without a connected library. Its window was resized from
1280×720 to 1920×1080 and the main shell, search, files/books, ebooks,
audiobooks, comics, music, Find your next, Saved picks, downloads and games
surfaces opened. Search text entry and clear worked. Empty-state controls and
the game RomM setup form opened.

The pass opened the music shelf sort/filter overflow, source sync/provider
choices and an OpenSubsonic form, and the offline download limit dialog (closed
without saving). Settings screens opened for General, Appearance, Video
Playback, Parental Controls and Connectors. Checked settings included language,
regional and metadata language lists, startup destinations, theme, display
scale, fit-to-screen calibration (canceled), accessibility, grid/list mode
(restored to grid), audio channel and quality choices, codecs, subtitle
languages/styling, and the PIN setup screen (canceled). Connector categories
filtered to server/live TV, files/storage, reading/audio, tracking/requests,
games and cloud streaming. Plex direct, Jellyfin and RomM setup forms rendered.

Evidence and screenshots are retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-xvfb/commit-9c1ecea94/`.
No account credentials or server were supplied, so the pass did not submit
connections, start playback, exercise downloads with media, or qualify live
service behavior. Provider authentication, LAN discovery, voice input and
network-dependent buttons remain unqualified.

### Exact-source hosted runs

Desktop workspace workflow run
[`50680940481`](https://github.com/snapetech-org/pleazyng/actions/runs/50680940481)
passed its Linux, Windows and macOS production-host compile and same-engine
window-lifetime jobs at source `9c1ecea947f4f580cd5f46de1a13a3251ec6dc7d`.
It did not launch the full app or click through the desktop user interface.

Android workflow results tied to source
`9c1ecea947f4f580cd5f46de1a13a3251ec6dc7d` include:
[`50681249593`](https://github.com/snapetech-org/pleazyng/actions/runs/50681249593)
(Fire TV; passed signed and same-source settings flows),
[`50681249672`](https://github.com/snapetech-org/pleazyng/actions/runs/50681249672)
(universal Pixel Tablet; exact release APK and same-source QA APK passed setup,
full Android interaction coverage is running),
[`50681249727`](https://github.com/snapetech-org/pleazyng/actions/runs/50681249727)
(universal Android Automotive; passed release and same-source media flows), and
[`50681249581`](https://github.com/snapetech-org/pleazyng/actions/runs/50681249581)
(Android API 28; passed release playback flow). Fold run
[`50687110752`](https://github.com/snapetech-org/pleazyng/actions/runs/50687110752)
is building its same-source QA APK. Current iOS run
[`50686792120`](https://github.com/snapetech-org/pleazyng/actions/runs/50686792120)
is building the simulator app. The old Fire Tablet run
[`50681249494`](https://github.com/snapetech-org/pleazyng/actions/runs/50681249494)
still records a separate emulator boot timeout before app installation; the
newer `50685730296` build failure and corrected-path retest are described above.

iOS run
[`50671861241`](https://github.com/snapetech-org/pleazyng/actions/runs/50671861241)
successfully built a simulator app from source
`4ec1031ae6227cee2695ec2a1433dbc8b9d105b8` and passed its iPhone
authentication/server-choice flow. Its iPad flow failed while Maestro queried
the Add Jellyfin form: the retained failure screenshot shows that form rendered
with the autofocus keyboard open, while the XCUITest hierarchy request stalled
for several minutes. Evidence is retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50671861241-ios/`.
The iPad flow now dismisses the keyboard before checking the form hierarchy;
its contract check passes, and exact-source rerun is pending against the
reusable simulator-app checkpoint from current iOS run
[`50686792120`](https://github.com/snapetech-org/pleazyng/actions/runs/50686792120).
That current-source run is still building the app from
`9c1ecea947f4f580cd5f46de1a13a3251ec6dc7d`. Fold run
[`50671861223`](https://github.com/snapetech-org/pleazyng/actions/runs/50671861223)
also used source `4ec1031ae6227cee2695ec2a1433dbc8b9d105b8`. Its same-source
QA APK passed the release posture smoke, then its interaction suite failed;
emulator diagnostics then hung for over an hour. We canceled the known-bad run
after saving its failed-step/status record at
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50671861223-fold/fold-job-status-before-cancel.json`;
GitHub then completed the `always()` upload. The downloaded evidence under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50671861223-fold/`
shows that the Android emulator went offline while Maestro launched the final
"Android Back preserves route and root ownership" flow; it is not a failed app
assertion. The diagnostic commands now have bounded ADB timeouts and explicit
evidence paths. The API 28 playback Back assertion failure from run
`50671861339` was superseded by current-source run `50681249581`, which passed
its release playback and source interaction flow. A fresh current-source Fold
run remains pending. These are active, passed or unqualified lanes as stated,
not a full platform pass.

No physical phone/tablet, vehicle, Apple TV, Android TV hardware, Windows
desktop session, macOS desktop session, tvOS, Tizen or webOS full-app
interaction has been qualified by this execution milestone. The overall goal
remains open; implementation tests and host compilation do not substitute for
those interactions.

### Latest pushed source — 2026-12-20

The network-stream timeout fix is commit
`7a421714873d04da26cee0754ad135f10e63574e` on
`qa/headless-build-qualification-20261218`. It raises the MPV network timeout
for slow network VOD HLS transcodes to 60 seconds while preserving the existing
bounded segment retry policy. Focused policy tests pass (2 tests), and the
commit hook passed all repository checks.

The exact-source Linux x64 release app built locally and launched under a
task-private Xvfb display with isolated data/config/cache paths. Its
`libapp.so` SHA-256 is
`9024b0496f99a62992eeca9a301bb3e709a1ff667ec23d2a6a2121494e20ebb0`. The
click-through opened Files and books, Public libraries, Settings, Video
Playback, Default Quality and Audio Channels menus, General settings, and the
Language picker. Evidence screenshots are in
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-xvfb/commit-7a4217148/`.
This is a limited exact-source UI smoke, not a complete Linux feature pass;
service-backed playback and sign-in were not available in the isolated profile.

The tested application source is `7a421714873d04da26cee0754ad135f10e63574e`.
Commit `3a388336255ea9281d52637a662442802db01fa8` corrects a playback-flow
assertion without changing application code.

Current interaction runs include:

- [Fold exact-source retry](https://github.com/snapetech-org/pleazyng/actions/runs/50705444846), passed the basic, authentication and library flows, then failed the codec sample's `Paused` label assertion
- [Universal Pixel Tablet exact-source retry](https://github.com/snapetech-org/pleazyng/actions/runs/50705455415), passed the basic, authentication and library flows, then failed the same codec pause assertion
- [iOS/iPad retry](https://github.com/snapetech-org/pleazyng/actions/runs/50715062243), reusing the verified app from `50695744345` with its matching product source SHA; running
- [Android API 28](https://github.com/snapetech-org/pleazyng/actions/runs/50702410297), passed with the corrected playback flow from commit `3a388336255ea9281d52637a662442802db01fa8`
- [Fire Tablet](https://github.com/snapetech-org/pleazyng/actions/runs/50699432216), exact-source APK build passed; install/interaction was blocked because the hosted ARM64 emulator did not finish booting without KVM

Dispatch runs `50705196189` and `50705205681` failed at source checkout because a malformed full SHA was supplied; neither reached an app. Their logs are retained at `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50705196189-fold-checkout-failure.log` and `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50705205681-tablet-checkout-failure.log`. The retries above use the verified full SHA for `d279d32ae2d4a0b3c3cbf7cf9a91cc49747bc464`.

The first Fold run's AV1 fixture reached playback and the Pause control was
tapped. The retained Android media-session log reports `playbackState=PAUSED`;
its accessibility hierarchy reports `Paused`. Maestro then spent over a minute
across the Pause assertion and tap while the five-second on-screen control
window expired, so the later `Play` button visibility assertion failed with
controls hidden. The screenshot and hierarchy are under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50695739071-fold-artifacts/android-release-interaction-evidence/pleazyng/pleazyng/build/maestro/diagnostics/2026-12-21_003459/Codec sample - AV1 Opus ASS and SRT/`.
Both exact-source retries reached the UHD Dolby Vision codec fixture. Their
Android media-session logs report `playbackState=PAUSED`, and the Pixel Tablet
screenshot at 0:12 shows the visible Play and track controls. The screenshot
and hierarchy are under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50705455415-tablet-artifacts/universal-tablet-interaction-evidence-50705455415/pleazyng/pleazyng/build/maestro/diagnostics/2026-12-21_021007/Codec sample - UHD Dolby Vision TrueHD and PGS/`.
The failure was the persistent `Paused` text assertion, which is not exposed in
that overlay. The flow now reveals playback controls and checks for the visible
`Play` action before continuing to the track panel. Its flow-contract suite
passes 12 tests; exact-source Fold and Pixel Tablet reruns are pending.

The Universal Pixel Tablet run reached the TV alphabet rail regression flow, but
its onboarding helper opened **Appearance** and then looked for the **Force TV
mode** switch there. The captured Settings hierarchy shows this is a test route
error: the switch belongs to **General**. The helper now opens General and uses
`scrollUntilVisible` to reach the switch. Failure evidence is retained at
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50695741479-pixel-tablet-artifacts/`.
The corrected universal-tablet retry is run
[`50705455415`](https://github.com/snapetech-org/pleazyng/actions/runs/50705455415)
and is still building its interaction APK.

The iOS source app build in
[`50695744345`](https://github.com/snapetech-org/pleazyng/actions/runs/50695744345)
passed and published a verified simulator-app checkpoint (SHA-256
`dd90f3e534c77fb2209e58c21decf14c95c9fe8328b58c1a05cefbc2e8809475`, source
`7a421714873d04da26cee0754ad135f10e63574e`, attempt 1). On the hosted iOS
simulator, Maestro's first startup/accessibility wait took over two minutes;
the retried auth and server-choice flow reached the sign-in screen, but its
10-minute action limit expired before the iPad flow could start. The app,
accessibility and Maestro evidence is under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50695744345-ios-artifacts/`.
The step timeout is raised to 20 minutes. Retry
[`50706753138`](https://github.com/snapetech-org/pleazyng/actions/runs/50706753138)
reuses this verified app checkpoint; its iPhone auth/server-choice flow passed,
but its iPad flow failed after opening Add Jellyfin. The screen hierarchy and
screenshot show the expected form and its accessible **Hide keyboard** control;
Maestro's generic `hideKeyboard` command stalled for 13 minutes, then the
flow-level retry restarted at the sign-in screen and could not find
`Connect to Jellyfin`. The flow now taps the keyboard's exposed **Hide keyboard**
control directly and does not restart the navigation sequence. Run
[`50714905967`](https://github.com/snapetech-org/pleazyng/actions/runs/50714905967)
reached app-checkpoint verification but failed because its product-source SHA
did not match the reused app. Run
[`50715062243`](https://github.com/snapetech-org/pleazyng/actions/runs/50715062243)
uses the checkpoint's verified product-source SHA and is running.

API 28 run
[`50696011127`](https://github.com/snapetech-org/pleazyng/actions/runs/50696011127)
installed and launched the app, signed into the local Jellyfin fixture, opened
`Alpha Archive`, started playback and returned to its detail page. Its final
Maestro `Pause`-not-visible assertion failed although the screenshot showed the
expected detail page and Play button. The redundant assertion was removed and
the flow now waits for `Overview`. The 11 Maestro flow-contract tests passed.
The exact-source retry
[`50702410297`](https://github.com/snapetech-org/pleazyng/actions/runs/50702410297)
passed release-APK smoke plus API 28 auth, library browse, playback and return.
Its interaction APK SHA-256 is
`b2f24e529f2543f80d8a29e145a9709fe7a5ad52189fdbc75535a8a4c09b9169`; release
APK SHA-256 is `a8eeff3b6264202883318ea2017ee6c42ce4beb891613ac628bf0382aa9f2770`.
Evidence is retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50702410297-api28-artifacts/`,
and the full run log is
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50702410297-api28-complete.log`.
A mistyped source input was canceled before app interaction in run `50702346580`;
its status record is retained at
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50702346580-invalid-source.json`.

Automotive universal run
[`50696013876`](https://github.com/snapetech-org/pleazyng/actions/runs/50696013876)
passed the 12 release-APK checks, 11 same-source checks, and parked setup on
both APKs. Its Amazon ARM64 lane failed before app install: the hosted emulator
reported that KVM was unavailable and did not complete boot. Logs and both
variant artifacts are retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50696013876-automotive-artifacts/`;
the failed-run log is
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50696013876-automotive-amazon-failed.log`.
A live runner-queue snapshot at 2026-12-21 00:37 UTC showed no available
private ARM64 runner capacity, so no duplicate hosted retry was started.

[Fire TV run `50696008209`](https://github.com/snapetech-org/pleazyng/actions/runs/50696008209)
passed the signed release APK install, Leanback launch and D-pad smoke, then
built the interaction APK from source `7a421714873d04da26cee0754ad135f10e63574e`
and passed the TV settings category/detail navigation flow. The tested signed
emulator APK SHA-256 is `776f3737969979fe98853f298f8f560182c05d3677e0613094adb92640fb5f71`;
the same-source interaction APK SHA-256 is `6a1132ad923bc399871bcd20ad24f39c78591caa70eaa6749c373fecd5507e99`.
The full APK, emulator logs and Maestro evidence are retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50696008209-firetv/`.
This remains a narrow flow set, not full Fire TV feature coverage.

The earlier Amazon Fire Tablet run
[`50691448330`](https://github.com/snapetech-org/pleazyng/actions/runs/50691448330)
failed before installation because its hosted ARM64 emulator did not boot; it
used older source `6519fc30`. Emulator diagnostics are retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50691448330-tablet-failure/`.
Exact-source run
[`50699432216`](https://github.com/snapetech-org/pleazyng/actions/runs/50699432216)
from product source `7a421714873d04da26cee0754ad135f10e63574e` completed the
same-source interaction APK build. Its hosted ARM64 emulator reported `kvm is
not enabled on this aarch64 host` and did not reach Android boot completion, so
the signed tablet APK was not installed and no app interaction was tested.
Logs and emulator diagnostics are retained in
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50699432216-firetablet-failed.log`
and `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50699432216-firetablet-artifacts/`.
Retry needs compatible ARM64 virtualization capacity.
The prior Automotive run
[`50691451348`](https://github.com/snapetech-org/pleazyng/actions/runs/50691451348)
also failed before app interaction because its hosted ARM64 emulator did not
boot. Its log remains at
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50691451348-automotive-failed.log`.

Desktop workspace run
[`50695951267`](https://github.com/snapetech-org/pleazyng/actions/runs/50695951267)
passed Linux, Windows and macOS production host compilation and the
same-engine window-lifetime probe on this source. It did not launch Pleazyng
or click through those desktop UIs. Apple compile run
[`50696178657`](https://github.com/snapetech-org/pleazyng/actions/runs/50696178657)
is building iOS, macOS and tvOS from this source.

The earlier iOS simulator flow in run
[`50686792120`](https://github.com/snapetech-org/pleazyng/actions/runs/50686792120)
failed because XCTest timed out while initializing Accessibility; its failure
screenshot shows Pleazyng still on the auth screen. Logs and screenshots are
retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50686792120-ios-evidence/`.
The new source run above is the retry.

Tizen native validation run
[`50696181385`](https://github.com/snapetech-org/pleazyng/actions/runs/50696181385)
passed, but its package job was skipped because the hybrid runner selection
does not permit a tester package on this task branch. A public hosted tester
package run
[`50696567830`](https://github.com/snapetech-org/pleazyng/actions/runs/50696567830)
passed and produced an ARM tester TPK from source `7a421714873d04da26cee0754ad135f10e63574e`,
SHA-256 `5c04462a2a243c8955a4249cf5372f91ac33343bd0a37a96acc3eadecc7d558b`.
The package metadata marks it `hardware_qualified: false`; it has not been
installed on a TV or emulator. The package and build provenance are retained
under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/tizen-arm-50696567830/`.
webOS remains blocked on the LG SDK license decision; no SDK was downloaded or
terms accepted. The overall goal remains open until all platform/build-form
lanes and the screen/control inventory are qualified or have specific,
evidence-backed blockers.

### Current cross-platform checkpoint — 2026-12-21

The QA branch is `qa/headless-build-qualification-20261218`. Checkpoint
`6e5081302` records the Automotive emulator pass; prior checkpoint
`a2443243d` records the active lanes and Tizen signing blocker.
The preceding code change `f2a5d3b819183a76e165b3970d4b64276cc05588`
corrects the Android codec flow to verify pause through the visible Play
action. Its 12 Maestro flow contract tests and 40 runner tests passed, and all
commit hooks passed at each checkpoint.

The iOS/iPad run
[`50715062243`](https://github.com/snapetech-org/pleazyng/actions/runs/50715062243)
passed authentication and server-choice on iPhone and iPad. It used the
verified simulator app checkpoint from run `50695744345`, product source
`7a421714873d04da26cee0754ad135f10e63574e`, and the corrected iPad keyboard
flow from QA commit `f447efa3219d17c242c50611df19c18dc6d571cd`. It did not
exercise signed-in iOS features or qualify tvOS.

The first exact-source Pixel Tablet attempt in run
[`50716095484`](https://github.com/snapetech-org/pleazyng/actions/runs/50716095484)
passed authentication, onboarding, library, search, playback, downloads,
Android Back and earlier settings checks. Its `Manage profiles and open
settings` flow was still tapping Subtitle Styling when the emulator
disappeared; the workflow later reported `device 'emulator-5554' not found`,
and the diagnostic logcat capture timed out. The saved artifact contains the
Maestro command log and emulator startup log, but no final device logcat or
screen hierarchy from the lost emulator. There is no recorded app exception,
so this run is classified as an emulator loss, not a passed settings flow or a
confirmed app defect. The failed evidence is retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50716095484-tablet-artifacts/`;
the failure log is
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50716095484-tablet-failed.log`.
Attempt 2 was canceled while rebuilding its interaction APK after the Fold
run identified a deterministic failure in the shared TV alphabet-rail flow.
The cancellation record is
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50716095484-attempt2-canceled-before-interaction.json`;
that attempt did not interact with the app.

Exact-source Android Fold run
[`50716083831`](https://github.com/snapetech-org/pleazyng/actions/runs/50716083831)
passed the selected release posture checks, nine core flows, two catalog
flows, six codec flows and earlier regression flows before failing the TV
alphabet-rail focus flow. The flow sent eight Right presses on a six-column
grid, then thirteen Down presses while expecting `Mike Matrix`. Its final
screenshot and accessibility hierarchy show `Oscar Orbit 4` focused and
results from `November Node` through `Tango Track`; no application exception
was recorded. Evidence is retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50716083831-fold-artifacts/`;
the failed-run log is
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50716083831-fold-failed.log`.
The shared flow has been corrected to use six Right presses to enter the rail,
twelve Down presses from A to M, then thirteen from M to Z. A flow-contract
test guards those steps. The flow-contract suite passed 13 tests, and the
Maestro runner suite passed 40 tests. The exact-source rerun is pending.

New exact-source runs were also dispatched: Fire TV
[`50722800010`](https://github.com/snapetech-org/pleazyng/actions/runs/50722800010),
Android API 28
[`50722823068`](https://github.com/snapetech-org/pleazyng/actions/runs/50722823068),
and universal Android Automotive
[`50722853919`](https://github.com/snapetech-org/pleazyng/actions/runs/50722853919).
Automotive completed successfully: its hosted x86_64 API 36.1 emulator passed
12 checks with the selected release APK and 11 checks with the same-source APK,
including media-browser discovery, media-host source selection, service
binding before activity launch, and parked setup. Both 10-command Maestro
flows completed. The same-source APK SHA-256 is
`97d22c3d04961359c777a1cdfbd08a7971ff649c3967565e0403bf594c1317fe`.
The ARM64 emulator lane was skipped; no physical vehicle was tested. Fire TV
`50722800010` and API 28 `50722823068` remain active. Pixel Tablet retry
`50716095484` was canceled before app interaction as described above. The
active runs use workflow revision `a6d3edcfdde4f45e86a0a3d05b3941516ba0f0aa`;
their app interaction APKs are built from source
`f2a5d3b819183a76e165b3970d4b64276cc05588`. Android app coverage is not yet
complete. Tizen x64 tester package run
[`50719207610`](https://github.com/snapetech-org/pleazyng/actions/runs/50719207610)
passed source validation and package inspection, and produced the TPK noted
above. The package transferred to the local Tizen 10 emulator but installation
failed with `Invalid certificate chain with certificate in signature`. The
installed Tizen SDK has no security profiles, and the available GitHub secret
names include no Samsung Tizen signing profile; only the development tester
certificate is available. The emulator therefore remains blocked before app
launch. The Tizen emulator is still running on private display `:94` and is
untouched by the user's desktop session.

An emulator-only re-sign attempt used a temporary author certificate and the
SDK's default distributor certificate on a copy of the TPK. The copy was
created, but SDB installation still failed with the same invalid certificate
chain error, so Pleazyng was not installed or launched. The attempt stopped
after the SDK certificate generator invoked the OS `secret-tool` helper and
raised a local protected-key access alert; no existing Samsung profile or
signing material was read or used. Task-generated private certificate files
and the temporary profile XML were removed. The signed-copy SHA-256 is
`cfdbc379181c74bbdf4c18b66cfb176891fc4aa0dd63f4484e18634ca8e340cd`; the
redacted command log and pre-install emulator screenshot are retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/tizen-emulator-signing-qa-50719207610/`.

The goal remains open. These runs cover selected journeys and platforms; they
do not exercise every user-visible feature, menu, control or build form.

### Follow-up checkpoint — 2026-12-21

The exact-source API 28 run
[`50722823068`](https://github.com/snapetech-org/pleazyng/actions/runs/50722823068)
completed successfully from app source
`f2a5d3b819183a76e165b3970d4b64276cc05588`. The selected release APK installed
and launched on an x86_64 API 28 emulator, and the source-matched APK passed
the playback journey. The release APK SHA-256 is
`a8eeff3b6264202883318ea2017ee6c42ce4beb891613ac628bf0382aa9f2770`; the
interaction APK SHA-256 is
`8e1f933991f712dea4ad23ee71b81ba3736644d6be87c6d9b9d6bd3f6a39cf77`.
Evidence is retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50722823068-api28-artifacts/`.
This covers install, launch and that playback flow, not all Android 9 features.

The exact-source Fire TV run
[`50722800010`](https://github.com/snapetech-org/pleazyng/actions/runs/50722800010)
also completed successfully from app source
`f2a5d3b819183a76e165b3970d4b64276cc05588`. The signed x86_64 release package
passed install, Leanback launch, foreground-process and D-pad smoke checks.
The same-source interaction APK then passed the TV settings navigation flow,
including Jellyfin onboarding, Playback quality, server connections, library
management and service/account destinations. Its SHA-256 is
`d79eac6d830e29a27f4f57b5a8cfe6764fa05f46b8aa21d8597ae85f1821fc55`; the
selected signed emulator APK SHA-256 is
`776f3737969979fe98853f298f8f560182c05d3677e0613094adb92640fb5f71`. The
670 MiB evidence artifact is retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50722800010-firetv-artifacts/`.
This remains emulator-only, selected journey coverage.

Corrected-source Fold run
[`50727851916`](https://github.com/snapetech-org/pleazyng/actions/runs/50727851916)
was dispatched with the six-column alphabet-rail flow fix at source
`c4e3b19ca87e2898a579229e61bd1c27dae9965e`; it is queued. An exact-source iOS
and iPadOS simulator run
[`50728273414`](https://github.com/snapetech-org/pleazyng/actions/runs/50728273414)
was dispatched from the same commit and is building its simulator app. Both
results are pending. After the Fold result, the universal Pixel Tablet retry
will use the corrected shared flow. Neither pending run expands coverage to
every app feature.

Desktop workspace-view run
[`50728651105`](https://github.com/snapetech-org/pleazyng/actions/runs/50728651105)
passed its Linux `ubuntu-24.04`, Windows `windows-2025` and macOS `macos-26`
jobs from workflow source `c4e3b19ca87e2898a579229e61bd1c27dae9965e`. The
jobs compiled the production native hosts and exercised same-engine workspace
window lifetimes. They did not launch the full app or test the desktop UI.

### Current exact-source retest — 2026-12-21

The QA branch is pushed through source
`e426dee1fccc155fa82c50d3b0ca7b98e053fee6`. The change from the previous local
Linux app build (`a5dbd09c06b7164fa764cae95899e0a1ee620dba`) modifies only the
TV onboarding Maestro flow, its flow-contract test, and the changelog; it does
not change Dart application code. The Linux desktop interaction pass therefore
uses the `a5dbd09c` app binary under isolated Xvfb display `:99`, with the
unchanged app code shared by `e426dee1`. It opened Files and books, used its
sort and status-filter menu, opened Podcasts, searched the Apple Podcasts
directory for Planet Money, subscribed in the isolated QA profile, opened its
episode list, used the episode action menu to mark an episode finished, and
confirmed it appeared in the Finished filter. Settings search for `audio`
opened the Video Playback page, and the Audio Channels chooser showed Original,
Up to 5.1, and Stereo. This is a manual route slice, not full Linux coverage.
Screenshots are retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/`, including
`linux-current-source-podcast-search.png`,
`linux-current-source-podcast-finished-filter.png`,
`linux-current-source-settings-search-audio.png`, and
`linux-current-source-settings-audio-channels.png`.

The exact-source Pixel Tablet run
[`50774838445`](https://github.com/snapetech-org/pleazyng/actions/runs/50774838445)
completed with a failure in the TrueHD/PGS media journey; its release build,
same-source interaction APK, emulator, authentication, profile/settings, and
music journeys completed. The failed matcher initially found the currently
selected `English · Surround 7.1 · TrueHD · 7.1` item, then the test tapped that
same item and could not find the track list after reopening the picker. The
flow now targets the fixture's alternate English AC3 track so it verifies an
actual stream change. Failure screenshot, hierarchy, command log, and emulator
log are retained in
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/tablet-run-50774838445/`;
a fresh tablet run is required for the revised flow.

The exact-source Fire TV run
[`50774854112`](https://github.com/snapetech-org/pleazyng/actions/runs/50774854112)
passed its direct Jellyfin onboarding and D-pad settings journey. It did not
run the Pixel Tablet, iOS, legacy Android, or Automotive lanes.

Exact-source run
[`50765596299`](https://github.com/snapetech-org/pleazyng/actions/runs/50765596299)
from `82370ca37f66ae45c4db16fb2cbd9ee530429f4f` passed Pixel Fold posture
checks and the first 16 same-source app journeys, then failed its sixth codec
sample on an accessibility-label matcher. The hierarchy captured at failure
shows the Japanese FLAC/5.1 track in the player control label as
Japanese · Japanese 5.1 FLAC · FLAC · 5.1, Audio & Subtitles; the old matcher
required whitespace after Japanese and rejected the visible middle-dot
separator and trailing control name. This is a QA false negative, not evidence
that the track is absent or unselectable. The matcher now accepts that label
shape, with a regression test, and requires a fresh Fold run before this lane
can be marked passed. Failure hierarchy and emulator logs are retained under
/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/fold-run-50765596299/.
Exact-source iOS/iPadOS run
[`50765756561`](https://github.com/snapetech-org/pleazyng/actions/runs/50765756561)
from `82370ca37f66ae45c4db16fb2cbd9ee530429f4f` was building its simulator
app. The Android API 28 run
[`50765640110`](https://github.com/snapetech-org/pleazyng/actions/runs/50765640110)
and universal x86_64 Automotive run
[`50765711086`](https://github.com/snapetech-org/pleazyng/actions/runs/50765711086)
passed selected journeys from the same earlier source; neither result covers
all controls or features.

The Amazon ARM64 Automotive run
[`50765731021`](https://github.com/snapetech-org/pleazyng/actions/runs/50765731021)
failed before installing or launching Pleazyng. It built the same-source APK,
downloaded and verified the selected ARM64 release APK and receipt, then
started the Android Automotive ARM64 emulator in software CPU mode. Its log
reports that KVM is unavailable and ARM64 emulation may not work without
hardware acceleration; the emulator did not report Android boot completion
within the 15-minute deadline. This is an emulator-capacity blocker, not a
confirmed app failure. Failure log and retained emulator output are under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50765731021-automotive-amazon-artifacts/`.
The Automotive ARM64 interaction result remains open.

The goal remains open across every platform and build form. The current runs
and manual Linux path cover selected surfaces only; no release artifact,
simulator, emulator, host compile, or widget regression is counted as proof
for a different architecture, platform, screen, or control.

### Linux desktop settings sweep and Fire TV playback revisit — 2026-12-24

The Linux x64 debug bundle built from source `b515672caec5ecfe27a16912162f8a029dce0724`
was launched with an isolated XDG profile under Xvfb display `:225`. Its
1,008-file bundle tree SHA-256 is
`7dbc7a633a8594756b4cd27df989aca28a0964c5f963f81207e53497a9a0be4e`. The
settings interaction pass exercised Appearance layouts and all four theme
choices; Accessibility text sizing and every toggle; Fit-to-screen calibration;
Display Scale; audio downmix, center boost, normalization and volume bounds;
default, remote and music quality; codec acceptance; subtitle preferences,
styling and colors; seek and sleep intervals; autoplay, skip and marker
policies; player-setting persistence menus; player controls and pre-roll.
Changed values were restored and checked. The runtime log
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-open-media-fix-314570117/app-exact-b515672ca.log`
has no Flutter or unhandled-exception matches. Screenshots for this pass are
under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-open-media-fix-314570117/app-exact-b515672ca/`.
This is targeted Linux x64 debug UI evidence, not Linux ARM64, release-bundle,
Windows, or other platform qualification.

Fire TV run
[`51507052718`](https://github.com/snapetech-org/pleazyng/actions/runs/51507052718)
used source `450513b0ef63416e85cff7b5c57006209b143fe2`. The signed emulator APK
installed and launched, remote D-pad navigation passed, and fresh install,
Jellyfin onboarding, browse, and search flows passed. The playback flow failed
when its `Pause` matcher found no visible player control. Failure screenshot,
screen hierarchy, command history, and device logs are retained at
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/remote/run-51507052718-firetv-evidence/`;
the uploaded artifact is `firetv-interactive-evidence-51507052718` (artifact
`17738828814`). The signed APK SHA-256 is
`776f3737969979fe98853f298f8f560182c05d3677e0613094adb92640fb5f71`. The
Exact-source Fire TV run `51534589935`
([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/51534589935),
source `42f0e747b01af2060f9991ca24c8cb3b027cba4b`) installed the signed APK,
passed Leanback launch and D-pad navigation, and reached the playback flow.
The playback position advanced and the Android log shows the H.264 decoder
starting, but Maestro could not find `Pause` after D-pad Down. The retained
failure screenshot is black, so it does not establish visible picture output.
The separate TV player-key regression flow uses D-pad Center to restore hidden
controls. The shared playback flow now uses Center and presses Select only if
the surfaced control is Play. Retest `51547650656`
([Actions evidence](https://github.com/snapetech-org/pleazyng/actions/runs/51547650656),
source `6e333b173bcbef9d0b3c1491acf773c1cea5190e`) passed fresh install,
Jellyfin onboarding, browse, search, and Android Back coverage, then failed the
playback flow's final Back assertion. Device media-session logs show playback
started and the first Back ended the session. The failure screenshot and
hierarchy show the title detail screen with Play and Mark watched visible; the
flow incorrectly expected a second Back to reveal `Overview`. This is a flow
expectation defect, not evidence of a playback or Back defect. The test now
checks that one Back leaves playback and returns to title details. The artifact
`firetv-interactive-evidence-51547650656` (artifact `17753199975`, 389,669,609
bytes) is retained at
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/remote/firetv-51547650656/`.
The signed APK SHA-256 remains
`776f3737969979fe98853f298f8f560182c05d3677e0613094adb92640fb5f71`. A fresh
exact-source Fire TV run is required to qualify this correction.

Fold run
[`51534590032`](https://github.com/snapetech-org/pleazyng/actions/runs/51534590032)
used source `42f0e747b01af2060f9991ca24c8cb3b027cba4b` and reached the pending
track-choice regression before failing in `reveal_playback_controls.yaml`.
The saved hierarchy exposed `Show playback controls`; its full-screen
coordinate tap was followed immediately by the Android media session changing
from `PLAYING` to `PAUSED`. With the default click-to-toggle preference, that
coordinate tap follows the player-surface action instead of invoking the
accessibility action. This is a Maestro flow defect, not evidence that playback
or track selection failed. The shared helper now presses Tab, the player's
keyboard route into hidden controls. All 33 local flow-contract tests pass.
The failed run's screenshot, hierarchy and device log remain under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/remote/fold-51534590032/`.
A focused exact-source Fold rerun is pending.

Android ARM64 Fire Tablet lane
[`51539224549`](https://github.com/snapetech-org/pleazyng/actions/runs/51539224549)
used source `1f75f8a7c60922ace8c358ff013b497dccca7e9c`. Signed-package
verification passed and the same-source ARM64 interaction APK built
(`bd1a54fb5ea14beacafbf093e97ca285b5b5ae177a4679cd18e877f34583d94f`), but
QEMU 11's direct version probe failed because
`ANDROID_EMULATOR_LIBRARY_DIR` was unset. The emulator never booted, so this
run has no Fire Tablet UI result. The failure artifact is retained at
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/remote/firetablet-qemu-51539224549/fire-tablet-interaction-evidence-51539224549.zip`;
the signed package SHA-256 is
`34475864dbeab73a0ea4dd3534a96762303f3842a71cdc0c9264d33480e64b7e`. The lane
now exports the QEMU plugin directory for its version probe and emulator
launch. A fresh exact-source run is required. Its API 37 Pixel Tablet system
image is generic Android ARM64 emulator evidence, not Fire OS or a physical
Amazon tablet qualification.

The iOS simulator app-build job in run
[`51507152262`](https://github.com/snapetech-org/pleazyng/actions/runs/51507152262)
completed successfully from the older source `450513b0ef63416e85cff7b5c57006209b143fe2`.
At 2026-12-24 05:33 UTC its iOS interactive qualification job remained queued,
so no iOS screen or control result is claimed. The later exact-source iOS run
[`51537646511`](https://github.com/snapetech-org/pleazyng/actions/runs/51537646511)
used `63530f7334a5a43914a3becd1014a3390ed5055d`; its simulator-app build job
passed, but the separate simulator interaction job was canceled while queued
and had no executed steps. This is not iOS UI qualification. A fresh iOS run
[`51554179940`](https://github.com/snapetech-org/pleazyng/actions/runs/51554179940)
is building from exact source `b08e22f0585ca9c1161f7bd1e3047683137db144`.

The interactive QA goal remains open. These observations do not qualify the
complete feature surface or the other platform, architecture, artifact, and
device-class lanes.

### Linux Project Gutenberg OPDS — 2026-12-21

In the isolated Linux profile, the OPDS form’s Project Gutenberg shortcut
filled the official public catalog endpoint,
https://www.gutenberg.org/ebooks/search.opds/. Connect displayed “This source
did not grant access to the requested file.” A live HTTP request to the
endpoint returned an Atom feed successfully, and a direct adapter probe
reproduced the app error: the feed uses small data:image/png cover links, which
the adapter passed to its public HTTP URL validator. The fix decodes bounded
PNG, JPEG, GIF, and WebP data covers and ignores invalid optional cover links
so an image cannot reject an otherwise readable catalog. Mocked Atom and JSON
adapter regressions pass; a live adapter browse now returns 25 entries, with
Pride and Prejudice first. A Linux debug bundle from
`b565301e44e4d4c68b26478ccf5a23c738d7cc77` was rebuilt and launched under
isolated Xvfb display `:99`. The preset and Connect action now return to Files
and books and show the Project Gutenberg source. Opening it still displays
“Sign in again to reconnect this source” and no entries, so the UI browsing
route remains unresolved. The same isolated app profile also reports that it
cannot unlock saved streaming settings; this points to a secure-storage issue
but does not yet prove it is the cause of OPDS browsing. The successful adapter
probe and this UI result are retained separately under
/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/.

The SFTP and WebDAV add-source forms also displayed an S3-specific bucket
sentence beneath their folder field. The hint is now limited to S3, with a
widget regression covering SFTP, S3, and WebDAV. The rebuilt current-source UI
shows the bucket guidance on S3 and not on the WebDAV form; the focused widget
test verifies the SFTP case as well.

### Pixel Tablet TrueHD track picker — 2026-12-21

The Pixel Tablet failure in run `50774838445` first found a selected English
TrueHD track, so the broad matcher tapped the already-selected stream. The
follow-up picker assertion failed. The media fixture also contains English
AC3, and the flow now targets that alternative to test a real stream change.
The test-flow contract requires AC3 while excluding TrueHD and Surround from
that selector. Run the revised flow on a new immutable source commit before
classifying the picker failure as an application defect or marking this codec
journey passed. The full failure artifact is retained under
`/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/tablet-run-50774838445/`.
