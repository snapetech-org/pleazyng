# Find your next: fitted screen and controls

Implemented after the 2026-10-26 usability report. This supersedes the original
scrolling card presentation and the plan's navigation-only left/right TV behavior.

## Interaction and layout

- The current pick fills a bounded stage. Its artwork also supplies the full-page
  background: a backdrop is preferred, then the title's cover. A theme-colored
  scrim keeps foreground text legible. A new pick or profile replaces the artwork
  identity; a late cover load cannot repaint the next pick. Retry refreshes both
  foreground and background artwork.
- The artwork and synopsis fit the available height. Short windows put the title
  in the app bar. The Details route provides the full information.
- Physical left skips and physical right saves in LTR. The cues, buttons, and
  remote shortcuts mirror in RTL. Play, Watch, Read, Listen, and Details still
  use their media-specific destinations.
- The Options menu provides How it works and Hide from discovery. Undo and the
  main action stay visible. Save and skip feedback use a live region.

## Platform and input audit

The shared deck showed a swipe prompt with the same row of buttons on every
pointer-driven platform. It treated mouse drags as decisions and coupled the
remote's arrow shortcuts to the touch gesture toggle. A hybrid device could read
as a touchscreen while the user was using its mouse.

| Platform or input | Find your next behavior |
| --- | --- |
| Windows, macOS, Linux with mouse or trackpad | Labelled Not now and Save flank the card at wide sizes. They move directly below it in narrow or short windows. Pointer drags and trackpad gestures leave the current pick in place. |
| Android and iPhone/iPad with touch | Labelled swipe cues show the two directions. Drag progress and a release cue show when the current action will commit. The card exposes named accessibility actions, and Options offers both choices with a single tap. |
| Foldables, touchscreen PCs, and phones or tablets with a mouse or keyboard | The visible controls follow active input. A touch can start a swipe on the first gesture in the card area. Keyboard focus navigation exposes the buttons. |
| Android TV, Fire TV, tvOS, webOS, and Tizen | Labelled controls remain focusable. While the cover has focus, left/right decide, Select opens Details, and up/down move focus. A held direction makes one decision across card changes. |
| Accessible navigation | Labelled decision buttons are available directly. Touch exploration and horizontal focus navigation keep their usual behavior. |
| Reduced motion | The cover stays still during swipes. Direction, progress, and release feedback remain visible. |
| Native HarmonyOS NEXT | The separate native player has no Find your next screen. Android builds use the Android policy above. |

A drag commits only when released past the threshold. System cancellation,
a replacement card, or a reading-direction change clears the in-progress drag. Help uses the same touch cues or the corresponding
keyboard and remote guidance. The UI reuses existing localized decision labels.

## Artwork remediation

The previous screen did not consult DownloadProvider's downloaded artwork paths,
never tried alternate posters/album art after a failure, and rendered missing
source covers as an unexplained icon. It also used a generic swipe instruction
without a direction mapping and allowed descriptions to push actions off screen.

The screen now tries local artwork before network artwork, carries the library's
server identity onto sparse library items, ignores empty image paths, and tries
bounded same-title fallback paths. Source covers use the existing authenticated
SourceController route. Loading, unavailable, and retry states are distinct; no
retry control is offered when no artwork path or source resolver exists. Source
retry invalidates the cached miss and bypasses a corrupt cached cover file.
Artwork URLs and credentials are still omitted from saved-pick snapshots.

An item whose provider supplies no artwork still has a labeled fallback. The
screen does not download a book/video merely to manufacture a thumbnail.

## Validation

- Widget coverage checks bounded desktop and touch layouts from 320×320 through
  3840×2160, including 200% text, RTL, and narrow decision placement.
- Input coverage includes mouse clicks and drags, the first swipe after switching
  from mouse to touch, tablet mouse hover, keyboard and remote focus, key repeats,
  reduced motion, screen-reader controls, and the single-tap Options path.
- Physical screen readers, remotes, and touch-capable desktop hardware require
  device validation.

### Previous artwork validation

- Artwork checks cover local download precedence, alternate paths, stale future
  completions, loading/missing/retry transitions, cached misses, and corrupt local
  cover recovery. Existing optimized-image and RTL suites are also exercised.
- Namespace and placeholder checks pass for all new discovery copy. The existing
  repository-wide localization check has 216 unrelated missing SMB translations
  at the starting main revision b32e396c; baseline comparison confirms no added
  locale errors. Only discovery source hashes are updated here.
- The app-level TV discover focus regression passes after integrating main
  cdeebbd5. Targeted Dart analysis reports no issues.
- Hardware TV, phone and server-account qualification remains a device check;
  the tests exercise their Flutter layout and input paths.
