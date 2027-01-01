# Recover offline watch history

If a resume position or watched change fails five times, open Downloads under
the profile and server account you used while watching. Expand the unsent
items and choose **Retry** for one item or **Retry all** for the list.
On the Flutter TV interface, open **Auto-downloads** and choose **Send now**.
The TV preview shows up to four changes. The button covers the full count.

- Reconnect to the server first. If you see a sign-in hint, reconnect the
  original account. A different account cannot claim its history.
- Changes for the same title and owner go in order. A clock marks a later
  change waiting for an earlier one. Other titles can still succeed.
- A successful change leaves the list. If the server is unavailable or
  another attempt fails, the change stays available to retry. Closing the
  panel does not delete it.

## Verification

Queue two sessions for one title and a change for another. With the first
title failing, retry the batch twice in quick succession. Verify that only
one attempt reaches the failing server for that selection, its second session
waits and the other title clears. Reconnect and retry to check session order.
Repeat while switching profiles and check that no prior titles appear after
the switch. The automated service and Downloads tests use simulated servers.
