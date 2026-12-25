# Private connections

Use **Private connections** when the person who runs your media server gives you a network file, a QR code, a tailnet invitation or a Tailcat address. If the server already works, you can leave this feature alone.

This guide describes the source implementation for [Pleazyng #376](https://github.com/snapetech-org/pleazyng/issues/376). Check the [platform and testing notes](../maintainers/private-connections.md) before planning a rollout. A source change does not update an installed app.

## Where it works

Private Connections is integrated into the Flutter app on Android (including Android TV and Fire OS), Linux, Windows, macOS, iPhone/iPad, Apple TV, Samsung Tizen and LG webOS. The exact onboarding tools depend on the device: camera scanning is for supported phones and tablets; a TV can import a configuration or image, or receive setup from a phone. Build and device qualification is tracked separately for each platform in the [maintainer evidence table](../maintainers/private-connections.md).

The independent Vega and HarmonyOS clients support WireGuard, Tailscale/Headscale and Tailcat routes. Both accept pasted WireGuard config or a QR image and can pair Tailcat from a one-time phone QR. Vega stores the profile with its app-private keystore; HarmonyOS seals it using HUKS AES-GCM. On a later launch, each client loads its saved server and route details into its sign-in form. Media account credentials are not saved. HarmonyOS still needs SDK and device qualification.

The native Roku and PS5 clients can use any of those route types through a paired phone. The phone keeps the selected connection active and shares one HTTP or HTTPS media-server origin through a short-lived local gateway. Roku encrypts the paired gateway record with device-scoped crypto; PS5 encrypts it with AES-GCM in title-private app data. Neither client receives the phone's WireGuard key or tailnet state. Pair both devices on the same local network, then keep Pleazyng running on the phone while the TV or console uses that server. The phone-to-device link uses authenticated HTTPS; the selected private route protects the phone-to-server hop. This is a media-server route, not a device-wide VPN. Both implementations still need physical-device playback qualification; details are in the [separate-client status](../maintainers/private-connections-separate-clients.md).

There is no standalone Pleazyng media client for a web browser in this repository. The browser streaming gateway is a service path, not a browser edition of the media app, so Private Connections is not available there.

## What you need

Ask for the full **server address** including the port and any path. For example, `http://10.44.0.1:8096` points at Jellyfin on a private network. Ask separately for your normal media sign-in. The private connection gets you to the server. Your media account determines what you can watch.

| What you received | Choose |
| --- | --- |
| A WireGuard QR printed or displayed on another screen | **Scan a QR code** on a phone or tablet |
| A .conf file, PNG or JPEG on this device | **Open a file or QR image** |
| WireGuard text | **WireGuard**, then paste the whole file |
| An invitation to join a Tailscale network | Accept that invitation, then choose **Tailscale or Headscale** |
| A Headscale server URL | **Tailscale or Headscale**, then fill in the Headscale URL |
| A private Tailcat listener address beginning with tc | **Tailcat** |
| A TV with no camera or file browser | **Set up using my phone** on the TV |
| A Roku or PS5 with no VPN setup screen | Open **Private connection** there, then scan its one-time code in Private Connections on your phone |

A WireGuard QR contains a private key. Scan it inside Pleazyng. Avoid online QR readers, shared photo albums and public issue reports. Only use setup details from someone you trust.

## Save once and sign in

1. On the sign-in screen, open **Private connections**. Already signed in? Open **Settings → Add connection → Private connections**.
2. Pick a method from the table. Enter the server address. Give it a short name such as Home or Mum’s server.
3. Select **Test and save**. Keep the screen open while the check runs. If the server cannot be reached, the new setup is discarded and any existing saved connection stays in place.
4. From the pre-login screen select **Jellyfin**, **Emby** or **Plex** on the saved card. Pleazyng fills in the address. Sign in normally. When adding a server from settings, use the same address in the server form.
5. Reopen Pleazyng. The saved connection starts automatically. **Automatic** describes the setting. Choose **Test** to check the server now.

Each saved hostname or IP gets one route across the app on this device. Use different hostnames for different private servers. A second configuration for the same host replaces the first after confirmation. A different port or a switch between HTTP and HTTPS on that host will be blocked by the routed client. Other spellings, DNS aliases, discovered LAN addresses and public endpoints are different hosts. Do not add them as alternate addresses for a private-only server.

This is a device setting shared across local profiles. Only configure it on a trusted device. Anyone with access to connection editing can reveal the imported configuration. A children's profile is not a separate device security boundary.

## Connect Roku or PS5 to a phone route

Roku and PS5 do not run another copy of the VPN. Their pairing gives the device a short-lived local route to one saved server through Pleazyng on your phone. The phone and TV or console must share a local network during pairing and playback. The media server can use HTTP or HTTPS; the phone-to-device gateway is always authenticated HTTPS, and the selected private route carries requests from the phone to the server.

1. On Roku choose **Pair a private connection from your phone**. On PS5 open **Settings → Private connection → Pair with your phone**.
2. Keep the one-time QR code visible. It expires after three minutes.
3. On the phone open **Private connections → Scan a QR code**. Scan the TV or console code.
4. Compare the short pairing code on the TV or console with the code shown on your phone. Choose the saved connection that reaches this media server and tap **Pair device** only when the codes match.
5. The TV or console confirms that it saved the encrypted route. Sign in to Jellyfin, Emby or Plex on that device as usual.
6. Leave Pleazyng open on the phone and keep the selected private connection active while watching. If the phone app or route stops, playback fails closed; it does not switch that server to direct network access.

The QR code contains only a one-use local pairing address and key. The short code helps you confirm that the phone is pairing with the device in front of you. The phone encrypts the gateway profile before sending it. Roku or PS5 stores the paired server, local gateway address, gateway token and certificate; it does not receive the phone's VPN private key, Tailscale identity or Tailcat configuration. Start a new pairing if the phone's gateway changes or the saved connection is forgotten.

Other Flutter TV clients can still use **Set up using my phone** to receive their platform's supported configuration. That is a separate flow from the Roku and PS5 companion gateway.

## WireGuard for administrators

Create one peer per device on your existing WireGuard gateway. Give it access to the media server and any required private DNS service. Check both the gateway's forwarding rules and the return route. A gateway must be reachable from outside your network. Importing a file alone cannot make a gateway behind carrier-grade NAT reachable.

The following example uses documentation addresses and deliberately invalid key placeholders. Replace them with values from your own gateway. Never commit a real file.

```ini
[Interface]
PrivateKey = <device private key>
Address = 10.44.0.2/32
DNS = 10.44.0.53

[Peer]
PublicKey = <gateway public key>
Endpoint = vpn.example.org:51820
AllowedIPs = 10.44.0.1/32, 10.44.0.53/32
PersistentKeepalive = 25
```

Enter `http://10.44.0.1:8096` in Pleazyng if that is the actual private Jellyfin address. The endpoint is the WireGuard gateway. It may be a completely different machine.

- Use one Interface section, at least one address and one or more Peer sections. Each peer needs a public key, endpoint and allowed IPs. Optional fields include interface DNS IPs, MTU, ListenPort, peer PresharedKey and PersistentKeepalive. Use brackets around an IPv6 endpoint with a port.
- Use the editor to change the standard fields. System routing directives, scripts, DNS search domains and vendor-specific extensions are rejected. Export a plain client configuration instead. OpenVPN, proprietary obfuscation extensions and server configuration files are outside this importer.
- A numeric media address must be covered by AllowedIPs. For a hostname, include a reachable private DNS server in the file and its IP in AllowedIPs. Endpoint bootstrap uses the device resolver. Media hostname lookup uses the private stack.
- A default route in AllowedIPs does not make this a device VPN. The app bridge only dials the assigned media host and port. Other apps keep their existing routes. Keep access narrow at the gateway too.
- Treat keepalive as a network-specific choice. The example sends periodic traffic to preserve an idle NAT mapping. Omit it when unnecessary.

## Tailscale and Headscale

1. Put the server on the tailnet. Allow this new device to reach its media port. Use the peer's tailnet IP or full MagicDNS name, including the media port.
2. Choose **Tailscale or Headscale**. Leave the optional control URL blank for Tailscale. For Headscale, enter your administrator's HTTPS control URL. This is separate from the media server URL.
3. Choose **Test and save**. Scan the displayed sign-in QR with your normal browser or choose **Open sign-in**. Verify the identity provider and approve the new Pleazyng device. An administrator may also need to approve it. Return to Pleazyng.
4. Keep the server online for the test. If approval takes longer than the sign-in screen allows, try again.

The integration matches a peer IP or full peer DNS name before dialing. Subnet routers, exit nodes, short names and arbitrary public destinations are outside this mode. Each saved connection creates its own embedded client. On removal, also remove the device in the network administrator console when you want to revoke access. If a device expires, reauthorize it. Forget and enroll again if its saved identity is no longer valid.

## Tailcat for a media server

Tailcat is an alternative when the administrator can run a listener alongside the media service. A Tailcat address cannot connect to a plain Jellyfin, Emby or Plex installation by itself.

For a Jellyfin instance listening locally on port 8096, an administrator with the [Tailcat CLI](https://github.com/tailscale/tailcat/tree/v0.8.0) installed can serve just that port.

```sh
tailcat serve 8096
```

Keep the listener running. Share its complete pre-shared-key-enabled address privately. In Pleazyng select **Tailcat**, paste that address, and enter a media URL with the served port. For example, use `http://jellyfin.invalid:8096` if the server accepts that Host header. The client uses the Tailcat listener for the TCP destination. The URL still controls the request Host header, TLS identity and port. For HTTPS use a hostname covered by a trusted certificate. Avoid an address shared with any unrelated local service.

The client uses a fresh Tailcat client identity. A server requiring a specific pre-enrolled client key will need a different setup. The listener address must remain stable for automatic reconnection. See the project's instructions for saved server keys and region selection. Rotate the listener key when retiring access. A fresh ephemeral listener may produce a different address each launch.

Tailcat removes the Tailscale account and coordination-server requirement for this path. It still exchanges traffic with relay infrastructure, which can observe network metadata. Direct UDP is preferable for video. A rate-limited relay can cause buffering even when setup succeeds. Use infrastructure sized for your stream. Keep media authentication enabled.

## Pause, change or remove

- **Pause** stops the saved private connection and blocks new routed requests to that host. It does not switch the host to public access. **Resume** re-enables automatic use.
- **Test** requests the configured server URL without your media credentials. A sign-in challenge or redirect demonstrates that a server responded. The check does not verify a user's permissions, the product identity or streaming performance.
- Select the connection card to change its name or configuration. Test the replacement before relying on it. To change the server address, add the new address separately, then retire the old one.
- **Forget** removes the saved route. Requests may then go directly to that address. Remove the media account first if direct access would be inappropriate. Forgetting a connection does not revoke the administrator's keys, delete a file received by email or remove screenshots.
- Saved private connections are excluded from normal settings export. Set them up separately on a new device.

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| No camera or camera access denied | Open a PNG or JPEG, import a .conf file or use phone-assisted setup. Camera permission is optional. |
| QR isn't recognized | Include the entire square and white border. Reduce glare. Use the original image. Keep images under 12 MB, 16 megapixels and 8192 pixels per side. |
| Configuration rejected | Check for a client file under 64 KiB with all required fields. Remove unsupported directives at the source. Never send a private key in a support report. |
| Server outside allowed networks | Ask the administrator to include the server address and required DNS routes in the correct peer. |
| No response | Check HTTP versus HTTPS, port, private address, network permissions, gateway availability, certificate and device clock. A server returning a 5xx response also fails the check. |
| Tailscale approval succeeds but the test fails | Verify the device was approved, the media host is a visible peer and its port is allowed. |
| TV pairing times out | Start a new code. Check internet access on both devices. Confirm the phone is sending a file for the TV. |
| Works until the network changes | Pause and resume to recreate the tunnel and refresh endpoint lookup. Test again before restarting playback. |
| Secure storage is locked | Unlock the device or OS key store and reopen Pleazyng. Do not clear app data as a first step. |
| Playback fails after login | Test Direct Play, then transcoding. Check whether the playlist redirects to another origin. Private playback rejects such redirects. |

For support, share the platform, app version, connection type, failing step and the displayed error. Omit QR codes, URLs with tokens, Tailcat addresses, configurations, account details and private network identifiers.

## Upstream sources

Pleazyng issue [#376](https://github.com/snapetech-org/pleazyng/issues/376) requested this downstream feature. The PS5 request integration uses the source-patched networking surface from the upstream [EVO Player v0.14.5 release](https://github.com/sainsaji/EVO-PLAYER-PS5/commit/3d7804bf9cd7b08857f9b75057950193ef70df48) authored by [@enigmaticrex](https://github.com/enigmaticrex) in [@sainsaji's project](https://github.com/sainsaji/EVO-PLAYER-PS5); Pleazyng independently adapted the exact-origin phone-gateway route. Roku pairing uses the [BrightScript QR encoder](https://github.com/paramount-engineering/QR-Code-generator-brightscript) from Paramount Engineering, derived from [Project Nayuki's generator](https://github.com/nayuki/QR-Code-generator), with its debug output removed. See [UPSTREAM_ATTRIBUTION.md](../../UPSTREAM_ATTRIBUTION.md) and the [Roku third-party notices](../../roku/THIRD_PARTY_NOTICES.md).
