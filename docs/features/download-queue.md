# Manage the download queue

In **Downloads**, expand a show, season or album to manage one item. Use the
buttons on the folder to change several transfers at once. A folder can show
all three buttons when its items are in different states.

| Action | Items affected |
| --- | --- |
| Pause all | Running and queued items |
| Resume all | Paused items |
| Retry all | Failed items |

On the Flutter TV Downloads screen, open **More** for queue-wide actions.
**Retry failed downloads** covers failed items across the active profile.
Press OK on a running or waiting item to pause it, a paused item to resume it,
or a failed item to retry it.

Pause works offline. Resume and retry look up the server as each item's turn
arrives. If a server is unavailable, reconnect and try again. The notification
counts affected transfers, so several items on one server can contribute to
the same count. Other servers can still proceed.

## What happens during a batch

The app submits commands in selection order. Actual transfers can run in
parallel. New items added after the command starts are left alone. Repeated
presses skip items reserved by an active batch. Items that finish before their
turn are skipped too.

Switching profiles stops the remaining commands. A transfer already submitted
to the download manager can continue. On TV, reopen **More** after changing
profiles to choose from the current queue.

Unsent viewing progress has its own [watch history recovery controls](offline-watch-recovery.md).
