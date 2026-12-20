# Interactive application QA coverage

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
| Android x86_64 release APK, Pixel Fold emulator, Android 36 | Fold posture smoke against the exact release APK; broader flows against a same-source QA APK with Maestro timing | Runs `50493330471` and `50497445603` passed posture, core and real-catalog flows but failed in codec-sample track selection against the older release APK. Commit `c78a73ca2` reserves the Cast button's space before it appears and adds a geometry regression test. Run `50504079791` passed posture, built the same-source QA APK and passed all nine core flows, then stopped at Docker fixture startup for the catalog suite (exit 125). Commit `0b39ed60f` adds per-invocation fixture names and reports Docker startup errors. Run `50510097359` failed before checkout because the supplied source ref was abbreviated to `0b39ed60`; it did not test the app. Full-SHA Fold run `50510577173` from source `0b39ed60fc78daddadd1a27dabce6e41a4487505` passed posture checks, all nine core flows, and both catalog flows. It passed the UHD Dolby Vision media flow, then failed the web Dolby Vision audio/subtitle flow because the chapter sheet opened where the track panel was expected. Chapter metadata had inserted a toolbar button after the first frame and shifted the track selector. The player now reserves that slot while chapter or seekability data is loading; a geometry regression test passes, and the media flow rejects the wrong sheet. Full retest is pending. Latest exact-source run `50567656382` passed the posture and seven core journeys, then exposed a Maestro navigation assertion that expected the Connectors screen after only one Back from Game connections; the captured screen is the correctly restored Games screen. The flow now asserts Games, presses Back again, and waits for Connectors. A fresh Fold run is required. Full Android UI coverage remains incomplete |
| Android legacy API 28 | Playback journey exists as `android-9` in the Maestro runner | Not yet part of release qualification |
| Android TV | Keyboard/focus regression flows run on a phone emulator; a settings-navigation flow has a separate device target | Android TV device or TV emulator interaction run is still required |
| Amazon Fire TV signed release build | Signed ARM Fire TV package and matching signed x86_64 emulator package; install/Leanback/D-pad smoke and settings navigation | Run `50481442123` installed the exact signed package and passed Leanback launch, D-pad navigation, and the covered settings flow on the x86_64 emulator. This is narrow emulator coverage; physical Fire TV and full feature coverage remain open |
| Android tablet / foldable | Pixel Fold posture and app flows; signed Amazon Fire Tablet APK on a Pixel Tablet ARM64 emulator | Fold runs `50493330471` and `50497445603` passed posture, core and real-catalog flows before failing in codec-sample track selection. Run `50504079791` passed posture and all nine core flows, then stopped at fixture startup before catalog/media/regression flows. Run `50510097359` failed before checkout because the source ref was abbreviated; Fold run `50510577173` passed posture, core, and catalog checks but failed in media track selection; the toolbar geometry fix and focused regression test are in place, with a full retest pending. Tablet run `50457224671` verified the signed APK and receipt but its hosted ARM64 emulator did not boot under TCG, so the app was not installed. Amazon Vega is not covered |
| Universal Android Pixel Tablet x86_64 | Universal x86_64 release APK authentication flow; full Maestro and profile groups on a same-source QA APK | Run `50510637290` installed the exact release APK and passed seven core flows; its logout flow failed in setup because it re-onboarded from an authenticated route and then expected Discover without returning from a detail route. The flow now preserves the active session, backs out to Discover, then verifies logout. Corrected full-suite rerun is pending. Run `50510113653` failed before checkout on an abbreviated source ref and did not test the app. The canceled predecessor `50507740331` stopped while building the QA APK before app-level tests. Latest exact-source run `50567656415` passed authentication, onboarding, library, search, playback, downloads and Android Back. The settings flow then failed on the same one-Back navigation assertion as the Fold run; captured screen shows the app in Games. The Maestro flow and contract test are corrected, and this lane needs a fresh exact-source run. This lane does not qualify Fire Tablet ARM64 or Amazon Vega |
| Android Automotive | Universal music APK and signed Amazon Automotive APK; service-first media host and parked setup flow | Universal x86_64 runs `50497464762` and `50574699262` passed the 12 emulator/service checks and Maestro parked setup. Run `50555745765` passed these checks against the exact release APK (SHA-256 `53313fac744b6f0f36b752a494d537e3384982796e8c86a27ba34389ac6d6415`) and a same-source QA APK (SHA-256 `c51cc75d360b47762ec17254269b57b9d8686588b3d381cf90e8370c3f6f45c6`) from `98871fbc28a9789324b0e1b002fb80045a011da8`. Run `50574699262` built and installed the same-source QA APK from `676eac2ac264e1b15acb537287a02b82c8a52196` and passed service-first and parked setup on the universal x86_64 emulator. The Amazon ARM64 lane remains unqualified because compatible virtualization is unavailable; this does not qualify an OEM vehicle or Google Play AAB installation |
| Amazon Fire Tablet and Amazon Vega forms | Signed Fire Tablet APK has an ARM64 Pixel Tablet emulator lane; Amazon Vega has no interactive device lane | Fire Tablet run `50556664292` reverified the signed APK and provenance receipt, then its hosted macOS ARM64 emulator failed to boot under TCG without KVM/HVF; the APK was not installed. The timeout log and emulator output are retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50556664292*`. No compatible accelerated lane is currently established, so Fire Tablet remains unqualified. Amazon Vega is not qualified |
| iOS simulator | Verified simulator app on hosted iPhone 17 Pro / iOS 26.5, fresh-install authentication/server-choice flow | Runs `50489202958`, `50553187364`, and exact-source run `50561761116` passed iPhone authentication and server-choice. Run `50567656403` also passed iPhone, but reused the older app produced by release run `50372806088` (source `0c8dbb685fafe6cb6af65e152f853143391c1ec7`), not this branch's source. Exact-source run `50574838235` stopped before compiling the app because its hosted macOS runner had no Xcode 27.1 Duo SDK. Commit `065bc41b7` selects installed Xcode 26.5 without the device-archive-only Duo gate; corrected run `50576613541` is pending on source `4688208a45d48d82cfeedd1287c7c33cc31dd957`. Remaining iPhone functions and controls are unqualified |
| iPadOS | Verified simulator app on hosted 13-inch iPad / iOS 26.5, fresh-install authentication/server-choice flow | Run `50489202958` passed the flow. Run `50553187364` exceeded its 10-minute Maestro step limit while the slow iPad accessibility hierarchy was still being read; retained logs show the final return-to-sign-in assertion completed only after the CI timeout. The step limit is now 20 minutes in commit `ac65fc74c`. Run `50558791719` from exact app source `fe9b3ec3fde81ec2b88897569fba385341da5f41` initially failed after tapping `Connect to Jellyfin`, but the clean exact-source retry `50561761116` passed all iPad authentication and server-choice steps. Run `50567656403` used the older release app noted above; after the iPhone flow passed, the iPad simulator became unreachable during its first accessibility hierarchy read. Exact simulator screenshots, XCTest runner logs and app logs are retained in the run artifact. The latest exact-source pass is narrow and does not qualify other iPad functions or controls |
| tvOS | Native build and reliability checks exist; no complete UI interaction run is recorded here | Not yet qualified |
| Linux x64 / arm64 | Build, native and Flutter tests; desktop launch and interaction | Linux x64 release artifact and local source builds received exploratory click-through under isolated Xvfb, including navigation, media, settings, profiles, playback quality and audio menus, accessibility, language/RTL, themes and IPTV/lending forms. A blank custom public-library form exposed a generic error; commit `efa62f20097129d75e30497b2b062d0e9d0a59cc` adds field-level name and HTTPS validation with focused tests. After rebuilding that source, blank name, blank URL and insecure HTTP each showed the relevant localized validation. The `eaa044b96` build also passed IPTV source refresh, secure M3U import/removal, channel search/filter, group create/rename/delete, show/hide matching, channel-order navigation, and M3U/XMLTV export with file contents checked. On this same app-code baseline, settings search opened Subtitle Styling; QA exercised ASS Override and restored No, changed/restored font size, position, border size and background opacity, canceled text/border/background color changes, toggled margins, bold and italic and restored their initial states. Parental Controls content limits, PIN change, lock action and disabling were also exercised with controls left disabled. A follow-up isolated-Xvfb pass exercised Video Playback → Seek & Timing, Auto-Play & Skip, Music Playback, Behavior, Remember Player Changes, Prerolls and Advanced. This included skip-mode choices, timer and buffer fields, chapter and finish-time display, remembered audio/video behavior, motion presets and temporal filters, the MPV/GStreamer backend choice, hardware decoding, deinterlacing, experimental Dolby Vision and compatibility fallback; temporary values were restored. The preroll library picker reported no libraries because the test profile has no configured server, so preroll playback was not exercised. The launch log reports Pleazyng `v3.0.61+220`; its app code matches `eaa044b96` (the later branch changes are QA workflow, flow and documentation changes). Screenshots are under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/linux-headless-current/`. These are targeted exploratory settings checks, not exhaustive Linux UI qualification. Linux arm64 has no UI run |
| Windows x64 / arm64 | Portable/installer and ARM64 build forms | The x64 portable artifact rendered black and exited under Wine; that is not native Windows qualification. Workspace run `50576619380` passed native workspace-view compilation/window-lifetime checks on hosted Linux, Windows and macOS from source `4688208a45d48d82cfeedd1287c7c33cc31dd957`. It does not launch Pleazyng or qualify desktop UI. No native Windows app interaction or ARM64 app interaction run is recorded |
| macOS universal | Universal DMG launch and app interaction | Artifact was inspected but not launched; unqualified |
| Tizen / webOS | Build, packaging and platform-target tests exist; no full app interaction run is recorded here | Not yet qualified |

### Current retests (2026-12-19)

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

### Exact-source retests (2026-12-20)

- Fold run `50567656382` and universal Pixel Tablet run `50567656415` used the exact release APK from run `50372806088` for package smoke and built a same-source QA APK from `efa62f20097129d75e30497b2b062d0e9d0a59cc`. Both passed their build/install setup and the authentication, Jellyfin onboarding, library details, search, playback, downloads and Android Back journeys. Both stopped in `Manage profiles and open settings` because the flow returned from the Games connection list to the Games screen and checked for Connectors one Back too early. The failure screenshots and hierarchy are in their downloaded artifacts. `.maestro/subflows/settings_deep_checks.yaml` now asserts the Games screen, returns once more to Connectors and waits for the heading; the focused Maestro contract suite passes. A new exact-source Fold and Pixel Tablet run is required before counting these full suites as passed.
- iOS run `50558791719` selected exact app source `fe9b3ec3fde81ec2b88897569fba385341da5f41` but failed on the iPad immediately after tapping `Connect to Jellyfin`, before it found `Add Jellyfin server`. Its clean retry, run `50561761116`, passed the complete authentication/server-choice flow on both iPhone and iPad using the same source app. This qualifies only those entry surfaces for that source. The latest run `50567656403` reused the older release app, so it is not an exact-source test of this branch.
- iPhone/iPad run `50567656403` used the verified simulator app from release run `50372806088`, whose product source is `0c8dbb685fafe6cb6af65e152f853143391c1ec7`; it did not build the current interaction branch's app. iPhone authentication/server-choice passed. The iPad simulator became unreachable during the first sign-in hierarchy check, after about six minutes in Maestro. The simulator screenshots, XCTest runner logs and app logs are retained under `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50567656403-artifacts/`.
- Exact-source iOS run `50574838235` stopped before app compilation because `setup-flutter-apple` could not find Xcode 27.1 on the hosted `macos-26` image; the same workflow also requested the device-and-simulator Duo SDK even though this job builds a simulator app. The failure log is retained as `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50574838235-ios-failed.log`. Commit `065bc41b7` pins the source-build job to installed Xcode 26.5 and leaves the Duo SDK/archive gate in the release workflow. The exact-source replacement `50576613541` is pending.
- Desktop workspace run `50574578362` passed Linux and macOS production-host compile/window-lifetime jobs. Windows stopped during Flutter setup because `unzip` was missing, before application compilation; its failure log is retained as `/home/keith/Documents/qa/pleazyng-interactive-qa-20261218/run-50574578362-desktop-failed.log`. Commit `4688208a4` routes Windows through Pleazyng's setup action with archive extraction support. Replacement run `50576619380` passed its Linux, Windows and macOS host compile/window-lifetime jobs from exact workflow source `4688208a45d48d82cfeedd1287c7c33cc31dd957`. This workflow checks native desktop workspace-view host lifetime; it does not launch the full app or qualify desktop UI.
- The first three dispatches at `50567386432` (Fold), `50567386490` (Pixel Tablet), and `50567386588` (iOS) failed during source-reference or producer preflight, before product interaction. Their diagnostic files are retained under the QA root. They were corrected by sending the full source SHA and selecting the exact release producer. These orchestration-input failures are not app findings.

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
the fresh-install authentication/server-choice Maestro flow. The first
release-artifact run is pending. This does not yet cover every tablet route,
Amazon store services, or a physical Fire Tablet.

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
`.github/workflows/android-automotive-interactive-qa.yml`. The universal
release music APK uses a hosted Ubuntu x86_64 runner with KVM and an Android
Automotive API 36.1 x86_64 emulator. The signed Amazon Automotive APK uses a
hosted ARM64 macOS runner and software emulation; this ARM lane has timed out
before app install and remains unqualified. The successful universal run
`50497464762` verified the exact APK, installed it, confirmed Automotive media
service discovery, selected Pleazyng through the system media-source selector,
verified service binding before opening the manifest-resolved parked setup
Activity, then passed the Maestro Jellyfin setup navigation flow. The Google
Play Automotive AAB, physical vehicles and Android Auto projection still need
separate qualification.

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
