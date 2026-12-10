# IPTV recording ownership

Every scheduled recording has an execution owner. The programme guide offers
the configured Dispatcharr recorders by name, separately from local recording.

| Owner | What must stay running | Where recording bytes live |
| --- | --- | --- |
| A selected Dispatcharr server | That server and its capture/storage services | On the selected server |
| This device | Pleazyng and this device, awake through the recording | This device's profile recording folder |

Any configured Dispatcharr source in the current profile can record an airing
from another playlist. Pleazyng matches its guide channel to exactly one channel
on that server by TVG/EPG ID. Missing or ambiguous matches fail before a remote
write. No stream credentials are forwarded to an arbitrary server: the recorder
uses its own configured channel. The server's API credentials remain in the
profile's encrypted source configuration.

Local scheduling and local series rules show their running-device requirement
before confirmation. They remain useful for an awake desktop or TV; they do
not promise to wake a suspended TV or run after the operating system terminates
the app. For unattended capture while the playback device is off, select a
configured recorder in the guide.

## Durable dispatch and recovery

Before a remote write, Pleazyng saves a reservation journal with the originating
profile/channel/programme and selected recorder. Server reservations never
enter the local capture queue. A future local reservation can also be moved
from Recordings to a server; an atomic database transition prevents both the
local scheduler and the transfer from claiming it.

The recorder must return the exact channel and start/end interval in its
recording list before Pleazyng reports success. A lost response or failed
confirmation remains visible as pending, even if the server may already be
recording. The scheduler reconciles these reservations on startup, resume and
at most once per minute while running. The persisted attempt marker prevents
duplicate POSTs after restart, repeated taps or concurrent reconciliation.

An unsent journal can resume its first write. An already attempted write is
only checked by reads; it is never blindly repeated. Dispatcharr does not
provide a client idempotency contract in the adapter used here, so a missing
acknowledgement cannot safely be converted into another create request.
Definitive server rejection leaves a server-owned request failed. When moving
an existing local timer, definitive rejection returns ownership to that timer.
Connectivity failures do not silently select local capture.

Once acknowledged, the server is responsible for start/stop, reboot recovery,
capacity conflicts and storage. Closing Pleazyng does not cancel it. Server
recording management remains available through the Dispatcharr recordings UI.

## Local capture behavior

Direct streams and HLS use a 64 GiB recording budget. A direct capture stops
before a chunk would exceed that budget and retains already flushed media.
Disk-full/quota errors surface as storage failures. HLS archives retain complete
segments and their local playlists. Interrupted captures are kept playable;
successful capture is not claimed merely because the process reached a timer.
HLS stops immediately on storage, authentication, permission or malformed-media
failure. Only temporary transport/server failures receive the bounded retry;
retained segments remain a finite local playlist after either outcome.

Scheduler disposal waits for active capture finalization and pending dispatch
reconciliation before returning. Profile deletion similarly stops and joins its
workers before removing their files/catalog entries.

## Automated evidence

`test/services/iptv_recording_dispatch_test.dart` exercises independent recorder
selection, exact acknowledgement, duplicate prevention, ambiguous HTTP success,
restart reconciliation, rejected ownership and local/server claim conflicts
against real loopback HTTP and SQLite. The scheduled recording, guide lifecycle
and recovery suites cover interruption, retained media, deadline extension,
storage budget and profile cleanup. Device suspension/wake behavior and a live
Dispatcharr deployment remain separate acceptance checks.

See [recording storage](RECORDING_FORMAT.md) for format and archive details.
