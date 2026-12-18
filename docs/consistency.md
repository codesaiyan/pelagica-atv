# Consistency and data sources

Pelagica uses three kinds of data. Choose the kind first, then choose the source. Do not use a cache as the final word when the data must be fresh.

## Strong consistency (server is the final word)

These must reflect the server before the user acts on them, or must not silently drift from it.

| Data | Read rule | Write rule |
| --- | --- | --- |
| Sign-in, token, profile | Server check wins. A rejected token goes to reauth. | Server-first. |
| Playback resolution and stream URL | Always ask the server (`PlaybackInfo`). No cache. | Server-first. |
| Playback start, progress, stop | Player uses its own clock. | Server report is best-effort; local mirror updates at once so the UI shows the new point. The user-state sweep reconciles drift. |
| Favorite and played toggles | Optimistic UI. | Server-first. Update the mirror only after the server accepts. Revert the UI on failure. |
| Library membership (which libraries exist and show on Home) | Refresh `/UserViews` on warm sync (5 min cooldown), on reconnect, and after `LibraryChanged` reports folder changes. Removed libraries are deleted from the mirror at once; new libraries get a quick Home row then a walk. | Server owns the list. |
| Search for movies and shows | Always ask the server (`/Search/Hints`). No cache and no mirror. | Read-only. |

## Eventual consistency (SQLite mirror first)

These can be a little old. The mirror gives an instant answer and sync keeps it close. Live WebSocket events patch it sooner.

- Library grids and home library rows.
- Item metadata: title, overview, images, tags, years.
- Seasons, episodes, next episode and box-set members. (A full item fetch still refreshes the open detail page from the network.)
- Favorites lists, Continue Watching, and user watch state.
- Similar items, collections, person page and filmography.
- Media bar and artwork.

Source order:

1. SQLite mirror, when the scope is synced.
2. Network fallback, when the mirror is not synced for that scope.
3. `ShelfCache` / HTTP cache as display-only hints. They never override newer mirror or network data.

A synced empty answer is a real answer. Do not call the network just because a synced list is empty.

## Local only (no server)

- Subtitle style preference and per-series audio/subtitle track choice.
- Device ID, last-used player choices.

Strong local data: local writes win. Subtitle style is also copied to the server as a best-effort preference; eventual.

## Current implementation notes

- `MirrorSyncEngine.runSync` checks each warm job against its own cooldown: progress 15 min, views 5 min, delta 15 min, reconcile 15 min, favorites 10 min, user state 15 min.
- When `/UserViews` changes, removed views delete their items and meta keys, and `last_reconcile_sync` is cleared so new libraries are picked up on that pass.
- New libraries get `syncHomeQuick` (20 newest root items) before the full library walk, so Home shows the row early.
- `SearchModel` always asks the server. It uses no cache or local mirror. The mirror has no search index; the old `items_fts` table is dropped when the mirror opens.
- Writes for favorite/played are server-first. Playback progress updates local state at once and reports to the server as a best-effort write; the next sweep reconciles drift and the server remains the final word.
