# Checking playback sessions

A title can have several copies. A retry can switch copies or convert one to HLS.
Check the actual stream request alongside server progress, since a correct title
and resume position alone can hide a report sent for the wrong copy.

## Local regression

Build the browser site and generate a hardware kit with
`python3 scripts/qa/hardware.py pack KIT --revision "$(git rev-parse HEAD)"`.
Run `python3 browser/test_rooms.py SITE KIT` with Playwright, Chromium and FFmpeg
available. SITE is the unpacked browser app. Set CHROME to the Chromium executable
when using a system installation.

The Jellyfin fixture plays a generated clip, pauses and signs out. It compares the
session on the media request with every report, checks a source containing reserved
characters and requires exactly one stop with a positive position before logout.
The Vega Node tests cover alternate sources, conversion and delayed reports.

## Device checks

Use the library case in the kit for the installed build and distribution.
Use a disposable account with two distinguishable versions of one video and a
second title. Compare requests on a controlled server. Keep only redacted
observations in evidence.

1. Start the second version, pause, seek, resume and stop. Check the position
   and selected version in server history. Jellyfin and Emby positions use
   10 million ticks per second. Plex timeline positions use milliseconds.
2. On clients supporting recovery, reject the first stream and allow the next.
   Check the accepted source, including after conversion. A failed open before
   playback need not send a start. Track retries separately from title changes.
3. Switch titles while delaying the first report. Check for late updates to
   the wrong title. Sign out and check a different account for stray reports.
4. Repeat over the configured private connection. Let a progress request fail
   while media remains reachable. Check playback and navigation stay responsive.

Reports are best effort. A process kill or network outage can prevent a final
stop from reaching the server. Record delivery failures separately from incorrect
source selection. A local fixture run leaves physical device results untested.

## Encoder release

A timeline stop saves progress. A separate request asks the server to free a
conversion job. The packaged Chromium test switches from a paused direct video
to a conversion whose manifest returns HTTP 415. It checks for one authenticated
release matching that manifest even though the video never started.

For the encoderRelease hardware case, watch the server's job list alongside the
client. On Jellyfin and Emby compare both device and play session on the DELETE
to /Videos/ActiveEncodings. On Plex compare the session on the universal start
and stop requests. Delay the first stop while starting a replacement for the
same title. Check that the replacement and a second independent job continue
advancing after the delayed request completes. Repeat with direct playback as
a negative control. Use the same routing and private connection settings as
playback. Record counts, timing and player behavior without raw requests.

On Flutter clients this case covers a rejected Dolby Vision compatibility
probe. On Xbox repeat with a reopened multiview layout. On Roku and HarmonyOS
keep the account connected until the queue drains. Disconnecting, a network
failure or a terminated app can leave cleanup to the server's idle timeout.

## Console verification

On Switch 2, the host fixture uses the prepared player's Jellyfin parser and
report queue. With Jansson development headers installed, run
`bash console/tests/switch_sessions.sh PATH_TO_PREPARED_PLAYER/source`.
Check independent audio conversion shutdown, failed starts, live-stream IDs
and rapid title changes on the device.

On PS5 the provider fixture in `ps5/tests/controller.sh` exercises quality
limits, server-relative cleanup paths, failed opens and retained encoder
ownership on track changes. The transport fixture uses loopback HTTP and TLS
and rejects redirects. Device testing still needs a foreground library source,
an audio track change during conversion and a final stop. Live and cast
sessions retain their existing owners.

See the [hardware kit instructions](../../maintainers/console-hardware.md#check-conversion-cleanup)
for the per-platform observations and numeric review command.
