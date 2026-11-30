# Apple Music connector

Pleazyng offers Apple Music in Services on iPhone and iPad when its native
MusicKit bridge is present. Open Apple Music, grant permission, and search the
catalog in Pleazyng. Search results show songs, artists, and albums. Selecting
a song streams it through Apple's `ApplicationMusicPlayer` inside Pleazyng
when the Apple account has catalog playback access.

## Release configuration

1. Enable the MusicKit App Service for Pleazyng's iOS App ID in the Apple
   Developer account and sign with the matching bundle ID. Apple generates the
   developer token for MusicKit requests from that app.
2. Keep `NSAppleMusicUsageDescription` in the iOS Info.plist.
3. On a signed device build, verify permission, a catalog search, subscriber
   playback, a failed entitlement check, interruption, and profile changes.

MusicKit handles account authorization and playback. The user can manage access
under Media & Apple Music in iOS Settings. Pleazyng stops its active local music
session before starting Apple Music and stops the app-owned Apple Music session
when the connector closes or the profile changes. The connector uses streamed
catalog tracks. Local downloads, personal library import, and progress sync
with other servers are outside this integration's capabilities.

See [Apple's MusicKit setup](https://developer.apple.com/documentation/musickit/using-automatic-token-generation-for-apple-music-api).
