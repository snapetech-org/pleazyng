# Store listing copy

Store copy is platform-specific. Do not paste the shared cross-platform paragraph
into a TV or mobile listing without checking which features, controls and media
formats are present in that store's build. Product pages must describe the
app's own experience, not the features of another Pleazyng package.

See the [search baseline and screenshot plan](store-search.md) for the US and Canadian storefronts.

## Short descriptions

Google Play short description (69 characters):

> Watch movies, resume shows and play music from Plex, Jellyfin or Emby

Apple App Store subtitle (28 characters):

> Video Player, Music & Reader

Apple App Store en-US version keywords use the signed build’s supported sources.
The shorter lists of formats leave room for music and reader when the shared
subtitle is locked. Apple TV emphasizes live playback and omits offline saves.

| Platform | With the new subtitle | With locked app information |
| --- | --- | --- |
| IOS | Plex,Jellyfin,Emby,audiobooks,comics,ebooks,podcasts,IPTV,EPUB,PDF,CBZ,manga,offline,OPDS,media,RSS | Plex,Jellyfin,Emby,audiobooks,comics,ebooks,podcasts,IPTV,music,reader,EPUB,PDF,CBZ,manga,offline |
| MAC_OS | Plex,Jellyfin,Emby,audiobooks,comics,ebooks,podcasts,IPTV,EPUB,PDF,CBZ,manga,NAS,SMB,OPDS,DLNA,NFS | Plex,Jellyfin,Emby,audiobooks,comics,ebooks,podcasts,IPTV,music,reader,EPUB,PDF,CBZ,NAS,SMB,OPDS,TV |
| TV_OS | Plex,Jellyfin,Emby,audiobooks,comics,ebooks,podcasts,IPTV,movies,live,TV,M3U,NAS,SMB,DLNA,EPG,VOD | Plex,Jellyfin,Emby,audiobooks,comics,ebooks,podcasts,IPTV,music,reader,movies,live,TV,M3U,NAS,DLNA |

The Apple search metadata workflow defaults to inspection. Apply updates only
editable en-US drafts and shared app information. Normal draft preparation
also syncs these fields. Published versions require an approved update.
Use the subtitle for the broader player and reader features. Keep server
compatibility terms limited to supported sources. See [Apple’s product page guidance](https://developer.apple.com/app-store/product-page/).

Amazon Appstore short description (73 characters):

> Watch movies and shows from your Plex, Jellyfin or Emby server on Fire TV

AppStream summary (56 characters):

> Play movies, shows and music from Plex, Jellyfin or Emby

## Cross-platform package description

Use this for general-purpose desktop/package listings only when the package
supports the described controls and media. It is not a default for phone or TV
store listings.

> Search your Plex, Jellyfin or Emby libraries, resume a show or play an album. Pleazyng also opens local and network files, so you can listen to audiobooks and podcasts or read EPUB books, PDFs and comics without a media server.
>
> Choose audio tracks and subtitles, adjust playback speed and save supported titles for offline use. With a compatible server, you can also watch live TV, use DVR or start a Watch Together session with others who have access to the same title on that server.
>
> Bring your own media. Playback and offline access depend on your device, source and permissions.

## Amazon Appstore: Fire TV

Use this copy for the Fire TV listing. It deliberately limits its claims to
server-backed video browsing and playback with a remote; it makes no HDR,
Dolby Vision, downloads, Watch Together, or cross-device claim.

**Short description:**

> Watch movies and shows from your Plex, Jellyfin or Emby server on Fire TV

**Long description:**

> Find a movie for tonight or pick up a show where you left off. Pleazyng connects your Fire TV to your own Plex, Jellyfin or Emby server.
>
> Use your remote to browse your library, choose a title and start watching. During playback, switch audio tracks or turn on subtitles when your server provides them.
>
> You need network access and an account on a compatible server. Pleazyng supplies no movies, shows, channels or server accounts. Available titles and playback options depend on your server, account permissions, media and Fire TV device.
>
> Pleazyng uses Trakt but is not endorsed or certified by Trakt.

**Feature bullets**

- Browse movies and shows with your Fire TV remote.
- Connect to your Plex, Jellyfin or Emby server.
- Resume a show from the position saved on your server.
- Choose available audio tracks and subtitles.
- Bring your own library. No video content is included.

Keep the app title and publisher identity consistent with the installed app and
the seller account. Do not include prices, ASINs, unrelated platform names,
unverified media-quality claims, or screenshots from another form factor. Amazon
listing metadata must not state the app or IAP price.

## Google Play: Android phones, tablets and TV

> Pick up a show where you left off, find a movie on your watchlist or play music from your own Plex, Jellyfin or Emby server. Pleazyng is a media player for Android phones, tablets and TV.
>
> Choose an audio track or turn on subtitles while you watch. Adjust playback speed and audio sync, or watch in HDR or Dolby Vision on compatible devices.
>
> On supported devices and servers, you can download titles for offline viewing, watch live TV, use DVR or start a Watch Together session with people who can access the same media on your server.
>
> You need access to a compatible server. Pleazyng supplies no media or server. Available features and playback quality depend on your server, account, media and device. Pleazyng uses Trakt but is not endorsed or certified by Trakt.

Use current Android captures from the Play-signed build. Do not use Amazon-flavor
screenshots as proof of the Play purchase, review-access or entitlement flow.

## Apple App Store

The restrictions below apply only to signed Apple App Store packages. Unsigned
iOS, tvOS and macOS developer builds retain the full feature set available on
other platforms.

### iOS, iPadOS and tvOS description

#### iPhone and iPad

> Pleazyng lets you resume a movie, listen to an audiobook or pick up a comic where you left off on iPhone and iPad. Connect your Plex, Jellyfin or Emby server, or open your own local, network and cloud files.
>
> Watch and listen
>
> Search your libraries, manage your watchlist and choose from the audio tracks and subtitles your server provides. Play music, podcasts and audiobooks from compatible sources. Save supported personal media and books for offline use when your source explicitly permits it.
>
> Read books and comics
>
> Open EPUB and KEPUB books, PDFs, magazines and CBZ, CBR or CB7 comics. Book sources include OPDS catalogs (including Calibre and Kavita), Komga, Audiobookshelf and BookOrbit. Hardcover can import shelves and reading progress.
>
> Connect your sources
>
> Listening sources include OpenSubsonic and Podcast RSS/Atom, with discovery through Apple Podcasts and Podcast Index. File sources include SMB, WebDAV/Nextcloud, FTP/FTPES/FTPS, SFTP, NFSv3, DLNA, Google Drive, OneDrive, Dropbox and S3-compatible storage. Optional services include Trakt metadata/watchlists, OpenSubtitles search and your own SeerrNG requests.
>
> Public-library links include Open Library, Hoopla, Palace, cloudLibrary, BorrowBox, Cantook and Onleihe. Supported OPDS borrowing depends on provider access, and Hoopla titles open in Hoopla. Features and formats vary by device and source.
>
> Trial and lifetime access
>
> A 31-day free trial unlocks the paid features available in this Apple version, with no subscription or automatic charge. After it ends, access requires an optional one-time lifetime purchase at the App Store price shown.
>
> Content and availability
>
> Pleazyng provides no media, channels, catalog, accounts or content rights. Connect only sources you are authorized to access. IPTV supports user-supplied M3U URLs/files, Xtream Codes and Stalker/Ministra portals, plus compatible Tunerr or Dispatcharr feeds, for authorized channels, guides and supported VOD. No IPTV source is bundled or suggested. IPTV recording, time-shift and downloads are disabled.
>
> This Apple version excludes game streaming and emulation, including Steam and Moonlight/GameStream, as well as Stremio, debrid, torrent and magnet features.

#### Apple TV

> Pleazyng lets you browse your Plex, Jellyfin or Emby library with the Apple TV remote. Resume a show, put on an album or page through a comic on the big screen.
>
> Watch and listen
>
> Search your libraries, manage your watchlist and choose from the audio tracks and subtitles your server provides. Play music, podcasts and audiobooks from compatible sources.
>
> Read books and comics
>
> Open EPUB books, PDFs, magazines and CBZ, CBR or CB7 comics. Book sources include OPDS catalogs (including Calibre and Kavita), Komga, Audiobookshelf and BookOrbit. Hardcover can import shelves and reading progress.
>
> Connect your sources
>
> Listening sources include OpenSubsonic and Podcast RSS/Atom, with discovery through Apple Podcasts and Podcast Index. File sources include SMB, WebDAV/Nextcloud, FTP/FTPES/FTPS, SFTP, NFSv3, DLNA, Google Drive, OneDrive, Dropbox and S3-compatible storage. Optional services include Trakt metadata/watchlists, OpenSubtitles search and your own SeerrNG requests.
>
> Public-library access varies by provider. Compatible OPDS borrowing requires authorized access, while Hoopla titles open in Hoopla. Features and formats vary by source and Apple TV.
>
> Trial and lifetime access
>
> A 31-day free trial unlocks the paid features available in this Apple version, with no subscription or automatic charge. After it ends, access requires an optional one-time lifetime purchase at the App Store price shown.
>
> Content and availability
>
> Pleazyng provides no media, channels, catalog, accounts or content rights. Connect only sources you are authorized to access. IPTV supports user-supplied M3U URLs/files, Xtream Codes and Stalker/Ministra portals, plus compatible Tunerr or Dispatcharr feeds, for authorized channels, guides and supported VOD. No IPTV source is bundled or suggested. IPTV recording, time-shift and downloads are disabled.
>
> This Apple version excludes game streaming and emulation, including Steam and Moonlight/GameStream, as well as Stremio, debrid, torrent and magnet features.

### macOS description

> Pleazyng brings movies on your media server, music on a network drive and books on your Mac into one app. Connect Plex, Jellyfin or Emby, or open local, network and cloud files.
>
> Watch and listen
>
> Search your libraries, manage your watchlist and choose from the audio tracks and subtitles your server provides. Play music, podcasts and audiobooks from compatible sources. Save supported personal media and books for offline use when your source explicitly permits it.
>
> Read books and comics
>
> Open EPUB and KEPUB books, PDFs, magazines and CBZ, CBR or CB7 comics. Book sources include OPDS catalogs (including Calibre and Kavita), Komga, Audiobookshelf and BookOrbit. Hardcover can import shelves and reading progress.
>
> Connect your sources
>
> Listening sources include OpenSubsonic and Podcast RSS/Atom, with discovery through Apple Podcasts and Podcast Index. File sources include SMB, WebDAV/Nextcloud, FTP/FTPES/FTPS, SFTP, NFSv3, DLNA, Google Drive, OneDrive, Dropbox and S3-compatible storage. Optional services include Trakt metadata/watchlists, OpenSubtitles search and your own SeerrNG requests.
>
> Public-library access varies by provider. Compatible OPDS borrowing requires authorized access, while Hoopla titles open in Hoopla. Features and formats vary by device and source.
>
> Trial and lifetime access
>
> A 31-day free trial unlocks the paid features available in this Apple version, with no subscription or automatic charge. After it ends, access requires an optional one-time lifetime purchase at the App Store price shown.
>
> Content and availability
>
> Pleazyng provides no media, channels, catalog, accounts or content rights. Connect only sources you are authorized to access. IPTV supports user-supplied M3U URLs/files, Xtream Codes and Stalker/Ministra portals, plus compatible Tunerr or Dispatcharr feeds, for authorized channels, guides and supported VOD. No IPTV source is bundled or suggested. IPTV recording, time-shift and downloads are disabled.
>
> This Apple version excludes game streaming and emulation, including Steam and Moonlight/GameStream, as well as Stremio, debrid, torrent and magnet features.

Use the matching description for each Apple product page. Do not claim that Pleazyng verifies a provider's licenses; it does not. Make clear that users must connect only sources they are authorized to access. Book/source protocols and individual formats vary by device, provider, account and media. Review screenshots to ensure they show no bundled sample playlist, third-party branded catalog, suggested channel, or playable content before users configure their own authorized source. Do not use screenshots from non-Apple builds.

The main-branch Apple review-draft workflow syncs the matching description and
these reviewer notes to the exact editable version after draft preparation or
screenshot placement, then reads both fields back for verification. Inspect-only,
add-for-review and submit-for-review runs do not change listing copy. This
workflow does not submit a version for review.

### App Review notes for the restricted build

> This build uses the restricted Apple Store profile. App access and purchases: Settings → Pleazyng lifetime access. Parental Controls are available on every platform under Settings → Parental Controls: set a four-digit PIN, choose a content-rating limit (All ages, 7+, 13+, 16+ or 18+), optionally require the PIN for unrated titles, and require the PIN for live TV channels marked as restricted. Restricted playback stays unlocked for 15 minutes, and Lock Restricted Content Now ends that window. This is the in-app parental control declared in the Age Rating. Eligible Apple accounts can start the free 31-day trial; there is no subscription or automatic charge. After the trial, access requires an optional one-time lifetime purchase at the displayed App Store price. Use Restore lifetime purchase to restore an existing purchase. Steam gaming (library, cloud saves and Steam Remote Play), Moonlight/GameStream, RomM/emulator features, Stremio catalogs/add-ons, debrid integrations, torrent/magnet resolution and BitTorrent frameworks are excluded. They cannot be enabled by reviewer accounts, remote flags or hidden routes. Included services: user-configured Plex, Jellyfin and Emby; local files; SMB, WebDAV/Nextcloud, FTP/FTPES/FTPS, SFTP, NFSv3, DLNA and Google Drive, OneDrive, Dropbox and S3-compatible storage. Books/comics: OPDS (including Calibre and Kavita), Komga, Audiobookshelf and BookOrbit, with Hardcover shelf/progress import; supported formats are EPUB/KEPUB, PDF and CBZ/CBR/CB7. Listening: OpenSubsonic, Podcast RSS/Atom, Apple Podcasts and Podcast Index. Other optional services: Trakt metadata/watchlists, OpenSubtitles search and the user's own SeerrNG server for requests. Public-library access varies: compatible OPDS borrowing needs authorized provider access; Hoopla titles remain in Hoopla. Media types include video, music, podcasts, audiobooks, magazines and newspaper issues, subject to platform support. Public-library links include Open Library, Hoopla, Palace, cloudLibrary, BorrowBox, Cantook and Onleihe; in-app OPDS borrowing depends on provider access. Where the connected source explicitly permits it, iOS/macOS users can save supported personal media or books for offline use. Pleazyng supplies no content, channels, catalog, accounts or content rights; users must connect only sources they are authorized to access. IPTV accepts user-supplied M3U URLs/files, Xtream Codes and Stalker/Ministra portals, plus compatible Tunerr or Dispatcharr feeds, for channels, guides and supported VOD. Users confirm authorization before saving a source. The Apple build includes no preset, catalog or suggested source; IPTV recording, scheduled recording, time-shift and downloads are disabled. For IPTV flow review, use the optional fixture below; it contains two short test clips, not live TV. For personal-server playback, connect to Jellyfin’s official evaluation server at https://demo.jellyfin.org/stable with username demo and a blank password. Jellyfin operates the demo for evaluation/testing; Pleazyng does not operate it or provide its media.

> Optional IPTV playback fixture (enter manually): https://hiromot0.github.io/itv-test-media/playlist.m3u. It contains two 30-second Big Buck Bunny test clips with visible attribution under CC BY 3.0; no account is required. It is test media, not live television, and is not bundled or preloaded by Pleazyng. Rights/source: https://github.com/hiromot0/itv-test-media/blob/main/SOURCES.md. License: https://creativecommons.org/licenses/by/3.0/. Use it only to review playlist import and clip playback. The linked XMLTV guide is a synthetic optional schedule; check its expiry in https://hiromot0.github.io/itv-test-media/manifest.json before using it. Recheck the playlist URL before submission.

**Optional reviewer-entered IPTV fixture:** `https://hiromot0.github.io/itv-test-media/playlist.m3u`. The public project documents two entries that play the same 30-second Big Buck Bunny excerpt as HLS and MP4, with attribution under CC BY 3.0. It is test media, not a live TV service, and is not bundled, preloaded, suggested, or automatically connected by Pleazyng. Its linked XMLTV guide is a synthetic optional schedule for EPG testing; check its expiry in the [fixture manifest](https://hiromot0.github.io/itv-test-media/manifest.json) before using the guide. The publisher's [rights and provenance record](https://github.com/hiromot0/itv-test-media/blob/main/SOURCES.md), [review instructions](https://github.com/hiromot0/itv-test-media#review-steps), and [CC BY 3.0 license](https://creativecommons.org/licenses/by/3.0/) are public. Recheck the playlist before using it in App Review Information. If it is unavailable or Apple requests live broadcast review, use a provider-approved source and provide that provider's written authorization; do not substitute an unverified public IPTV aggregator.

Suggested App Review Information addition: "Jellyfin review server: https://demo.jellyfin.org/stable; username: demo; leave password blank. This server is operated by the Jellyfin project for evaluation/testing, not by Pleazyng: https://jellyfin.org/docs/general/community-standards/servers/. Optional IPTV import/playback fixture: paste https://hiromot0.github.io/itv-test-media/playlist.m3u under Settings → Connections → IPTV and confirm the rights statement. This third-party fixture contains two 30-second CC BY 3.0 test clips only; it is not live television and is not bundled with Pleazyng. Rights/source evidence: https://github.com/hiromot0/itv-test-media/blob/main/SOURCES.md and https://creativecommons.org/licenses/by/3.0/. No credentials are required."

Before adding this text to App Store Connect, ensure the submitted artifact was built with `APPLE_STORE_RESTRICTED=true`; retain the fixture's visible attribution and license link in the playlist and video. The sample covers import and short-form playback only, not live-channel availability. Do not provide copyrighted sample credentials or streams without permission.

Keep each product page focused on the Apple device it supports. Use captures of
the submitted iOS, tvOS or macOS build for that product page; do not mention
other mobile platforms or app marketplaces in Apple metadata.

## Microsoft Store

> Search your Plex, Jellyfin or Emby libraries, resume a show or play an album. Pleazyng also opens local and network files, so you can listen to audiobooks and podcasts or read EPUB books, PDFs and comics without a media server.
>
> Choose audio tracks and subtitles, adjust playback speed and save supported titles for offline use. With a compatible server, you can also watch live TV, use DVR or start a Watch Together session with others who have access to the same title on that server.
>
> Bring your own media. Playback and offline access depend on your device, source and permissions.
>
> Pleazyng uses Trakt but is not endorsed or certified by Trakt.

Use screenshots from the Windows Store package and show the desktop experience.
Do not imply that TV remotes, Fire TV, Apple devices or Android-only functions
are part of the Windows package.

## Samsung and LG TV stores

### Samsung TV

> Watch movies, pick up a show where you left off or play music from your Plex, Jellyfin or Emby server on your Samsung TV. Use your remote to search connected libraries, choose audio tracks and turn on subtitles.
>
> Pleazyng supports H.264 video up to 1080p with AAC or MP3 audio on Samsung TV. Your server may convert other formats for playback. Features depend on your server and TV.
>
> You need access to a compatible media server. Pleazyng does not supply a streaming catalog. Published and maintained by Snape Technologies Limited.

Search tags

> Plex,Jellyfin,Emby,media,video,music,movies,player

### LG webOS TV

Use this purchase disclosure only for the seven-day trial edition with the matching lifetime offer.

> Watch movies, catch up on shows or play music from your own Plex, Jellyfin or Emby server on your LG TV. Use your remote to browse your library, choose a title and start playing.
>
> Try all features for seven days, then unlock Pleazyng for life with a one-time purchase at a USD 2.99 base price. There is no subscription.
>
> You need access to a compatible server. Pleazyng does not provide media or a server. Available titles and playback options depend on your server, account, files and TV model. Pleazyng uses Trakt but is not endorsed or certified by Trakt.

Use actual captures from the matching Tizen or webOS package and TV model. Do not
claim HDR, Dolby Vision, a codec, audio format, resolution, IAP or playback
behavior unless that exact build and target device support it.

## Roku Streaming Store

On-device description

> Watch videos from your Plex, Jellyfin or Emby server on Roku. Browse your library with the remote or listen to a podcast from an RSS feed. Bring your own media and HTTPS sources.

Online description

> Choose a movie from your personal library or listen to the latest episode of a podcast on your TV. Pleazyng lets you browse your Plex, Jellyfin or Emby server with the Roku remote.
>
> Connect using your HTTPS server address and a Plex access token or your Jellyfin or Emby sign-in. You can also open an authorized MP4 or HLS stream or browse a public podcast RSS feed over HTTPS.
>
> Pleazyng includes no media, channels or server accounts. Playback depends on your source, network, file format and Roku device.

## Huawei AppGallery

For the HarmonyOS NEXT build only. Verify against the signed package before submission.

> Watch videos from your Plex, Jellyfin or Emby library on a HarmonyOS phone or tablet. Open a local file or media link, listen to podcasts from a public HTTPS RSS feed or pick up a PDF at the last page you read.
>
> Server playback requires a compatible file that your device can play directly. Use your Plex access token or Jellyfin or Emby account to connect. Pleazyng provides no media or server accounts.

## Store links

- Privacy policy: `https://github.com/snapetech-org/pleazyng/blob/main/PRIVACY.md`
- Support: `https://github.com/snapetech-org/pleazyng/issues`

## Listing and image audit

- For Amazon, use captures and text from the exact signed Amazon APK recorded
  in artifact provenance. Before resubmission, inspect every live icon,
  promotional-art and screenshot slot and verify the saved seller metadata.
- For Google Play, use Android Play capabilities and captures from the
  Play-signed build. Recheck the editable draft and its screenshot receipts
  before public production review.
- For Apple, inspect each platform's live version, attached build and review
  status before preparing a draft or replacement. Treat console state and
  available build numbers as volatile; keep current observations in the owner
  runbook and verify them again before upload. Use `prepare-apple-review.yml`
  with the exact successful source and upload run. Set a Store version and
  build-number override together only when the platform needs one. Keep
  editable versions out of App Review submission until the owner requests it.
  Match every screenshot to the exact product source and platform build.
- For Microsoft, use the Windows-specific copy and captures when preparing a
  listing for its assigned Store identity. Verify live publisher and listing
  state before delivery.
- For Samsung Tizen and LG webOS, treat package and image handoffs as manual
  store delivery. Verify seller acceptance and device qualification before
  making a public availability claim.
- Linux package summaries and Homebrew/Chocolatey/WinGet metadata are not mobile
  app-store listings. Keep their product scope and public status aligned with
  the package actually delivered.

The store screenshot review pack is maintained in
[`store-listing-assets/README.md`](store-listing-assets/README.md). Synthetic
widget renders and mockups are not store screenshots.
