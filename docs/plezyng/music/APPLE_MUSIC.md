# Apple Music playback ownership

Apple Music catalog playback uses MusicKit's app-scoped
`ApplicationMusicPlayer` on supported iOS builds. The connector screen browses
and starts a queue; the app-owned `AppleMusicPlaybackService` keeps the queue
and shared mini-player alive after the screen closes. The native Music app's
queue is not used.

## Ownership and recovery

- Video, music, files/podcasts/audiobooks, narration and karaoke claims retire
  Apple Music through `PlaybackCoordinator` before taking audio ownership.
- Detail-page theme songs remain silent while an Apple Music queue owns audio
  or waits for the prior player to retire. Themes cannot overlap a paused queue
  or a late catalog/native startup when navigating between media details.
- Stop cancels both a playing queue and a play request waiting for another
  player to release audio. A replacement queue waits until the previous native
  stop finishes, so a delayed teardown cannot stop the replacement.
- Profile changes, the beginning of profile rebinding, failed authorization
  and MusicKit authorization revocation stop playback and clear the queue.
- Native play and skip completion reapply any newer stop/pause request. A late
  MusicKit operation cannot revive playback after a profile or player change.
- Pause, resume, next, previous and seek share native queue state. Seek stays
  within the reported duration. OS interruption preserves the queue and does
  not cause Pleazyng to force playback to resume.
- The service owns lifecycle observation. It suspends polling when the app is
  hidden and refreshes on resume even when the connector/mini-player is not
  mounted. Poll failures keep stop/retry available and a later valid state
  clears the error.

The iOS background audio mode allows MusicKit playback to continue while the
app is in the background. This is distinct from running Flutter polling in
the background; Apple controls the underlying audio engine.

## Evidence and remaining qualification

The Dart method-channel and service suites cover queue controls, transitions
to other playback owners, pending play cancellation, delayed native stop,
profile rebind, unavailable native state, revocation, interruptions and
lifecycle refresh. They run without an Apple Music account and therefore do
not establish signed-device playback, subscription provisioning, phone-call
audio focus, Bluetooth output or Control Center behavior. Those require an
iOS build and account/device acceptance.

The focused Apple Music and theme-transition run passes 51 tests, including
pending owner acquisition, late theme URLs and asynchronous native theme open.

Primary API references:

- [ApplicationMusicPlayer](https://developer.apple.com/documentation/musickit/applicationmusicplayer)
- [MusicPlayer playback states](https://developer.apple.com/documentation/musickit/musicplayer/playbackstatus)
- [Queue skipping](https://developer.apple.com/documentation/musickit/musicplayer/skiptonextentry())

Implementation: `lib/services/music/apple_music_playback_service.dart`,
`lib/services/music/apple_music_kit_client.dart`,
`ios/Runner/AppleMusicKitPlugin.swift`. Regression suites:
`test/services/music/apple_music_playback_service_test.dart` and
`test/services/music/apple_music_kit_client_test.dart`.
