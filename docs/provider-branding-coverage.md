# Provider branding coverage

Title hand-offs and some legacy provider surfaces use a layered mark resolver:

1. Bundled provider assets render first and work offline.
2. Curated Simple Icons marks render for known providers.
3. If neither source has a mark, a configured build can hotlink the official-domain logo from Brandfetch's Logo API.
4. If no logo can be loaded or no client ID is configured, the existing neutral provider monogram remains.

The Simple Icons selection uses a bounded set of constant glyph and color references. Provider aliases and normalized slugs resolve within that curated set, allowing release builds to omit the rest of the font. New providers without a curated entry use the remote-logo or monogram fallback.

External-access entries supply their curated official host to the resolver. Connection-only services use a small map of canonical provider domains. The resolver validates host syntax and constructs a fixed HTTPS request to `cdn.brandfetch.io`; names, titles, search terms, account data, and credentials are never sent to Brandfetch. A remote request reveals the requested provider domain and the user's network address to Brandfetch.

Brandfetch's Logo API requires a public client ID and its published usage rules require hotlinking rather than caching. The app uses Flutter's network image pipeline and does not save remote logos as local or offline assets. Configure the ID in release builds with `--dart-define=BRANDFETCH_CLIENT_ID=...`. After written approval for a restricted provider, add its canonical domain to the comma-separated `BRANDFETCH_APPROVED_DOMAINS` list. AllDebrid (`alldebrid.com`) and TorBox (`torbox.app`) remain gated unless explicitly listed. The client ID is public and must not be treated as a secret. The service may be left unconfigured; all screens keep their bundled marks and monogram fallback.

## Connectors catalog

Every card includes a plain-language description and an offline visual. Pleazyng draws its own artwork for servers, file sources, reading, audio, tracking and streaming. The reusable components are `ConnectorArtworkBand` and `ConnectorEmblem` in `lib/widgets/connector_artwork.dart`. Third-party marks appear on a separate solid background with clear space and their original colors and proportions. The catalog loads its artwork from the app bundle and makes no logo lookup request.

| Connector | Artwork in Connectors | Source or usage guidance |
| --- | --- | --- |
| Jellyfin | Unmodified project icon | [Jellyfin branding](https://jellyfin.org/docs/general/contributing/branding/) and [CC BY-SA 4.0 artwork](https://github.com/jellyfin/jellyfin-ux/blob/master/branding/SVG/icon-transparent.svg). Use only to identify interoperability. |
| Google Drive | Unmodified product icon | [Drive API branding](https://developers.google.com/workspace/drive/api/guides/branding). The action includes a tooltip. |
| Dropbox | Unmodified Dropbox glyph | [Dropbox developer branding](https://docs.dropboxapi.com/dropbox-api/docs/developer-resources/branding-guide), for in-app Dropbox functionality. |
| Audiobookshelf | Unmodified project logo | [Official GPLv3 project asset](https://github.com/advplyr/audiobookshelf/blob/master/client/static/Logo.png). |
| Komga | Unmodified project icon | [Official MIT project asset](https://github.com/gotson/komga/blob/master/.github/readme-images/app-icon.png). |
| Seerr | Unmodified project icon | [Official MIT project asset](https://github.com/seerr-team/seerr/blob/develop/public/android-chrome-192x192.png). |
| Plex, OneDrive, Premiumize | Pleazyng symbols | [Plex](https://www.plex.tv/press/brand/), [Microsoft](https://www.microsoft.com/en-us/legal/intellectualproperty/trademarks) and [Premiumize](https://www.premiumize.me/legal) require permission or a license for this type of logo reuse. |
| Apple Music | Pleazyng music symbol | [Apple Music identity guide](https://marketing.services.apple/apple-music-identity-guidelines). The supplied Listen/Watch/Pre-add marketing badges are for their specified Apple destinations. This card opens in-app MusicKit. |
| Trakt | Pleazyng watch-history symbol | [Trakt API Use Policy](https://developer.trakt.tv/docs/api-use-policy) allows approved logo assets under its branding guide. The connector uses original artwork until that exact asset and its usage rules are verified. The existing About attribution still applies. |
| AllDebrid and TorBox | Pleazyng cloud symbols | [AllDebrid legal terms](https://alldebrid.com/legal/) and [TorBox API terms](https://api-docs.torbox.app/docs). See the partner approvals below for other surfaces. |
| Emby, BookOrbit, Hardcover, MyAnimeList, AniList, Simkl, MDBList, Real-Debrid, Stremio-compatible add-ons | Pleazyng symbols | The artwork identifies the capability. Permission covering a bundled third-party mark for this placement has not been verified. |
| IPTV, local folders, WebDAV, SMB, SFTP, FTP/FTPS, NFS, DLNA, S3-compatible storage, OPDS, OpenSubsonic, Podcasts | Pleazyng symbols | These cards identify protocols, formats, or source types. The card artwork does not represent a particular vendor. |

Exact asset sources, checksums, credits, and license notices are bundled in `assets/provider_marks/sources.json` and `assets/provider_marks/NOTICE.txt`. Keep marketing artwork and screenshots out of the catalog unless the provider's grant covers use in a distributed third-party app.

## Partner approvals for the remote logo resolver

- **AllDebrid:** its public legal terms reserve reproduction rights for its visual artwork. The resolver keeps its mark as a monogram unless `alldebrid.com` is included in `BRANDFETCH_APPROVED_DOMAINS` after written approval. This prevents enabling the general Brandfetch client ID from silently turning on the restricted logo.
- **TorBox:** its API Developer Terms require brand-asset use to follow published guidelines or written permission. Keep `torbox.app` out of `BRANDFETCH_APPROVED_DOMAINS` and leave its connection mark as the neutral monogram until permission is confirmed.
- **Other external destinations:** keep the provider's canonical host in the directory and do not substitute an unrelated company's logo. For future bundled artwork, record source, license, and attribution in `assets/provider_marks/sources.json` and `assets/provider_marks/NOTICE.txt`.

A build that has the Brandfetch client ID configured can render remote logos for the eligible destinations without adding individual logo assets. Provider API credentials, affiliate credentials, and commerce agreements remain separate and are used only by their existing connection or server-side broker flows.
