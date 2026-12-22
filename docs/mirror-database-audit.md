# Mirror Database Audit

Audit date: 2026-12-21
Updated: 2026-12-22
Scope: `Pelagica/Shared/Mirror/` and the SQLite mirror schema
Method: static code review

This audit covers the mirror schema, indexes, read and write paths, storage choices, and database file lifecycle safety. It does not measure runtime timings. No code changed. UI and player runtime findings live in `docs/runtime-audit.md`.

## Status

Fixed on 2026-12-22:

- Findings 1 and 5: prune, delete and view replace read only IDs and delete set-wise.
  `removeItems` walks only new IDs per pass.
- Finding 3: `MirrorDatabase` counts in-flight calls. `stop` waits for tasks and
  calls before file removal.
- Finding 4: `setCollectionMembers` skips unchanged lists and writes only the delta.
- Finding 8: Resume index fixed, `season_id` and `collection_members(item_id)`
  indexes added, deferred index check covers every expected name, and old index
  names drop on open. `EXPLAIN QUERY PLAN` runs on a synthetic 5,000 item mirror
  confirmed: grid uses `idx_items_grid`, resume uses `idx_items_resume_rank`,
  box set pages use `idx_collection_members_sorted` as a covering index, and
  `nextEpisode` ranked lookup used `idx_items_series` plus a temp B-tree sort.
  The `idx_items_next_up_series(series_id, next_up_rank, id)` partial index now
  removes that sort. `localLeafState` still scans the full table (finding 7).
- Finding 9: `PRAGMA optimize` and a passive WAL checkpoint run after sync and
  on stop, only while the app is active.

Open: findings 2, 6, 7, 10, 11, 12, 13 and 14. Measurements used a synthetic
mirror; no real Jellyfin library measurements were taken.

## 1. Executive Summary

The mirror is a disposable local cache with one SQLite file per profile. It uses WAL, a GRDB `DatabasePool`, and schema version 3. A version mismatch deletes the file and starts a full resync. The schema is reasonable for this job. The main reads are indexed well, and all database work runs on the `MirrorDatabase` actor, off the main actor.

There are no critical findings.

The largest wins are in four areas:

- Stop reading large `dto` blobs when the code only needs IDs.
- Stop doing per-row SQL work in upserts, deletes, and favorite syncs.
- Close the file-lifecycle gap, so file removal waits for every mirror caller, not only coordinator tasks.
- Add a background guard and maintenance step for sync, checkpoint, and `PRAGMA optimize`.

Fix those before adding more indexes or filter-specific indexes. Measure first with `EXPLAIN QUERY PLAN` and real library data.

Tables are `meta`, `views`, `items`, `collection_members`, and `sync_seen`. Search is server-only, so FTS5 is not used and not needed.

## 2. Prioritized Findings

### [CRITICAL]

None. Database work already runs off the main thread. Writes use one actor and one GRDB pool.

### [HIGH]

#### 1. Prune, delete and view replace read DTO blobs for no reason

- **Layer & Category:** Database / Read amplification and memory.
- **Where:** `MirrorDatabase+Writes.swift` (`pruneLibrary`, `removeItems`), `MirrorDatabase.swift` (`replaceViews`), `MirrorDatabaseSQL.swift` (`deleteItemRow`).
- **What Happens Under the Hood:** `dto` is the largest column. `pruneLibrary` selects `rowid, id, dto` for every local row. `removeItems` does the same for each deleted item. `replaceViews` does the same for revoked library rows. `deleteItemRow` then reads only `row["id"]`. This loads every DTO in a library into memory just to compare IDs and row IDs. A large library causes avoidable disk reads and memory use.
- **Optimization Goal:** Read only IDs and row IDs. Delete set-wise in SQL.
- **Production-Safe Fix:** Change the selects to `rowid, id`. Better, pass kept or deleted IDs in a temp table and delete `items` and `collection_members` in SQL in batches. Keep the existing transaction, so a failure rolls back fully.

#### 2. `upsert` does a SELECT then an UPSERT for each record

- **Layer & Category:** Database / Write amplification.
- **Where:** `MirrorDatabaseSQL.swift` (`MirrorSQL.upsert`), `MirrorModels.swift` (`MirrorItemRecord.init`), `MirrorDatabase+Writes.swift` (`upsert`).
- **What Happens Under the Hood:** The full DTO is JSON-encoded before the unchanged check. For each record, the code reads the old `dto` with a `SELECT`, then runs `INSERT ... ON CONFLICT`. A 500-item page makes up to 1,000 statements and up to 500 large blob reads.
- **Optimization Goal:** One statement per row, and no old blob read when the row did not change.
- **Production-Safe Fix:** Add a small `dto_hash` or version column first, filled from the record at the API boundary. Or use a single-statement upsert with a `WHERE` guard on the changed columns, and encode the DTO only when the check passes. Measure time and WAL size before and after.

#### 3. File removal does not wait for mirror calls started by views

- **Layer & Category:** Lifecycle / File safety.
- **Where:** `MirrorCoordinator+Lifecycle.swift` (`stop`, `delete`, `clearCache`), `MirrorCoordinator.swift` (query methods).
- **What Happens Under the Hood:** `stop()` cancels and waits for coordinator tasks. It drops `database` at once, then waits in the lifecycle queue. A view can still hold the database through a query or a user-data call that started before `stop()`. That call is not in the tracked task list. `delete` and `clearCache` can remove files while that call is still running. The call can fail or write into a removed file.
- **Optimization Goal:** No file removal while any database call can still run.
- **Production-Safe Fix:** Track every read and write in one helper on the coordinator, or hold an in-flight counter on the database actor. Make `stop()` wait for that count to reach zero before the lifecycle queue removes files. Keep the existing generation check, so a late result is ignored.

### [MEDIUM]

#### 4. `setCollectionMembers` rewrites unchanged members

- **Layer & Category:** Database / Write amplification.
- **Where:** `MirrorDatabase+Writes.swift` (`setCollectionMembers`).
- **What Happens Under the Hood:** The method builds `existing` and `incoming` and compares them at the end. It still deletes every member and inserts every member before it returns `existing != incoming`. Every box-set sync causes index and WAL writes for data that did not change.
- **Optimization Goal:** No write when the member list is the same. Write only the delta when it changes.
- **Production-Safe Fix:** Return early when `existing == incoming`. When the list changes, delete only removed IDs and insert only new IDs, keeping the existing order in `sort_index`.

#### 5. `removeItems` repeats search work and deletes one row at a time

- **Layer & Category:** Database / Query planning and write amplification.
- **Where:** `MirrorDatabase+Writes.swift` (`removeItems`).
- **What Happens Under the Hood:** The search loop uses the full `toDelete` set as the frontier on every pass. It repeats `IN` queries for old IDs. It fetches each row and deletes items and `collection_members` one at a time.
- **Optimization Goal:** Each ID is searched once. Deletes run as set operations.
- **Production-Safe Fix:** Use only the newly found IDs as the next frontier each pass. Use a temp table and set-based deletes in chunks.

#### 6. Per-row updates for favorites and user data

- **Layer & Category:** Database / Write amplification.
- **Where:** `MirrorDatabase+UserData.swift` (`setFavoriteIDs`, `applyUserData`).
- **What Happens Under the Hood:** Both methods run one `UPDATE` per item inside one transaction. Favorites can be large, so a favorites sync can run hundreds or thousands of statements. `applyUserData` events are usually small, so this one is lower priority.
- **Optimization Goal:** Fewer statements for large favorite batches.
- **Production-Safe Fix:** Use a temp table or CTE with a set-based update for large batches. Keep the per-row path for single WebSocket events.

#### 7. `localLeafState` scans all Movie and Episode rows

- **Layer & Category:** Database / Read scan and memory.
- **Where:** `MirrorDatabase+UserData.swift` (`localLeafState`).
- **What Happens Under the Hood:** The user-state sweep runs every 15 minutes. It reads every Movie and Episode row and builds three ID sets in memory. No index covers `item_type IN ('Movie', 'Episode')`. On a large library this is a full table scan plus large sets.
- **Optimization Goal:** Bounded read and bounded memory per sweep.
- **Production-Safe Fix:** Add a covering index on `(item_type, id, played, playback_position_ticks)`, or a partial index for leaf rows. Measure memory and time on a real library first. If the result is still large, page the sweep by `id`.

#### 8. Index mismatch, missing indexes, and deferred index rollout gap

- **Layer & Category:** Database / Indexes.
- **Where:** `MirrorDatabaseSchema.swift` (immediate and deferred indexes), `MirrorDatabase.swift` (`ensureDeferredIndexes`), `MirrorLibraryPagePlan.swift` (filters and cursors).
- **What Happens Under the Hood:**
  - `idx_items_resume` is `(last_played_date DESC, id) WHERE resume_rank IS NOT NULL`, but `homeSnapshot` orders by `resume_rank ASC`. The index does not match the query.
  - `items(season_id, ...)` has no index, but episode fallback queries and cascade deletes use `season_id`.
  - `collection_members(item_id)` has no index, but deletes filter by `item_id`, while the primary key starts with `collection_id`.
  - The deferred `collection_members` index omits `item_id` from the box-set page order `(sort_index, item_id)`.
  - TV in-progress uses a correlated `EXISTS` on episodes. A small partial index for in-progress episodes by `series_id` may help on large libraries.
  - `nextEpisode` filters by `series_id` and `next_up_rank`, but the partial index covers `next_up_rank` only. A partial index on `(series_id, next_up_rank) WHERE next_up_rank IS NOT NULL` is a candidate after the required index fixes. Test it with `EXPLAIN QUERY PLAN`.
  - Library filters for `played`, `playback_position_ticks`, and `location_type` are not in `idx_items_grid`. Sparse filters such as `.inProgress` may scan much of the grid.
  - `ensureDeferredIndexes` only checks whether `idx_items_grid` exists. A new deferred index added later is skipped on existing v3 mirrors.
  - After deferred indexes exist, a full item upsert can update up to eight secondary indexes. More indexes raise write cost.
- **Optimization Goal:** Indexes that match real queries, with a rollout path that reaches existing mirrors.
- **Production-Safe Fix:** Fix the Resume index to `(resume_rank, id)` or remove it. Add the `season_id` and `collection_members` indexes. Check each deferred index by name, or bump the schema version. Run `EXPLAIN QUERY PLAN` on each slow query before adding a new index. Keep only indexes tied to measured queries.

#### 9. No WAL checkpoint or `PRAGMA optimize`

- **Layer & Category:** Database / Maintenance.
- **Where:** `MirrorCoordinator.swift`, `MirrorCoordinator+Lifecycle.swift`.
- **What Happens Under the Hood:** There is no WAL checkpoint and no `PRAGMA optimize` after sync or on close. `mmap_size` is set only when `configuration.readonly` is true. `synchronous` is not set on the open path.
- **Optimization Goal:** A query planner that sees current statistics, and bounded WAL growth.
- **Production-Safe Fix:** Run `PRAGMA optimize` and a passive checkpoint after sync and on close. Verify `PRAGMA mmap_size`, `journal_mode`, and `synchronous` on live writer and reader connections.

#### 10. Schema lacks `STRICT` and `WITHOUT ROWID` on small tables

- **Layer & Category:** Database / Storage and schema safety.
- **Where:** `MirrorDatabaseSchema.swift`.
- **What Happens Under the Hood:** Tables accept any column type. Small lookup tables such as `meta`, `views`, `collection_members`, and `sync_seen` still carry a rowid and an extra primary-key index.
- **Optimization Goal:** Type safety and less storage on small tables.
- **Production-Safe Fix:** Use `STRICT` for all tables. Use `WITHOUT ROWID` for small lookup tables. Keep rowid on `items`, because the code uses `rowid` for row identity and pagination. Any schema change needs a version bump and a full resync.

### [LOW]

#### 11. Offset pagination and extra round trips

- **Layer & Category:** Database / Paging.
- **Where:** `MirrorDatabase+Reads.swift`, `MirrorLibraryPagePlan.swift`.
- **What Happens Under the Hood:** Some library pages use `LIMIT` with `OFFSET`. Deep pages can cost more as the offset grows. Some reads do an extra round trip for a count or a follow-up query.
- **Optimization Goal:** Constant page cost.
- **Production-Safe Fix:** Use the existing cursor plan where it fits. Combine independent reads into one statement or one read call. Measure before changing the read API.

#### 12. `sync_seen` inserts one row at a time

- **Layer & Category:** Database / Write amplification.
- **Where:** `MirrorDatabase+Writes.swift` (seen ID writes).
- **What Happens Under the Hood:** During a cold walk, `sync_seen` stores every item ID. It is temporary and cleared at the end. Rows are inserted one at a time.
- **Optimization Goal:** Lower cost for cold walks.
- **Production-Safe Fix:** Use a prepared statement or batched multi-row inserts. Keep the table temporary and clear it at the end.

#### 13. `dto` BLOB duplicates many columns

- **Layer & Category:** Database / Storage.
- **Where:** `MirrorModels.swift`, `MirrorRows.swift`.
- **What Happens Under the Hood:** The JSON `dto` repeats `name`, `sort_name`, `overview`, `path`, image tags, and more. It is likely the largest storage and write cost. A user-data-only change can still rewrite the DTO.
- **Optimization Goal:** Less storage and less write cost.
- **Production-Safe Fix:** Do not rewrite the DTO for user-data-only changes. Consider moving rarely used fields to a sidecar `item_details` table or trimming unused fields. Measure file size and write time first.

#### 14. ID fields stay as `TEXT`

- **Layer & Category:** Database / Key design.
- **Where:** All mirror tables.
- **What Happens Under the Hood:** Jellyfin IDs are 32-character hex GUIDs, which are 128-bit values. SQLite `INTEGER` is signed 64-bit, and `BIGINT` uses the same storage. A 128-bit ID cannot fit without truncation or hashing.
- **Optimization Goal:** Keep IDs correct while making joins cheap if measurements show string keys are slow.
- **Production-Safe Fix:** Keep the Jellyfin ID fields as `TEXT`. If integer joins are needed later, add an internal integer key and keep the external ID in a unique `jellyfin_id TEXT` column. Map server IDs at the API boundary. This is a schema redesign, not a type change.

## Index review

Good matches:

- `idx_items_grid` matches library page filtering and sort order.
- `idx_items_favorite` partial index matches favorites.
- `idx_items_next_up` partial index matches Next Up.
- `idx_items_latest` matches the Home latest row.
- `idx_items_browse` and `idx_items_series` match parent and child lookups.

See finding 8 for the Resume mismatch, the missing `season_id` and `collection_members` indexes, the deferred-index rollout gap, and write cost.

## Search and FTS5

Search is server-only. The old FTS table is dropped on open, and the schema does not need FTS5. Keep it that way unless offline search is added later.

## Suggested order

1. Fix DTO reads in prune, delete and view replace. Fix `removeItems`, then `setCollectionMembers`.
2. Close the file-lifecycle gap in `stop`, `delete`, and `clearCache`.
3. Add the background guard, `PRAGMA optimize`, and the passive checkpoint.
4. Fix the Resume index mismatch and add the `season_id` and `collection_members` indexes. Fix the deferred-index check. Then test the `nextEpisode` `(series_id, next_up_rank)` partial index with `EXPLAIN QUERY PLAN`.
5. Change `upsert` and favorite updates only after measuring with `EXPLAIN QUERY PLAN` and real library data.
6. Add a covering index for `localLeafState`, or page the sweep if measurements show it is slow.
7. Change `STRICT`, `WITHOUT ROWID`, and the DTO layout in one schema version bump, with a planned resync.

UI, player, and background sync lifecycle findings are outside this database audit. See `docs/runtime-audit.md`.

## Verification gaps

- No real Jellyfin library measurements were taken.
- No `EXPLAIN QUERY PLAN` output was checked.
- No runtime profiling of mirror operations was done.
- No simulator or device test of mirror flows was run.
- No code changed.

## 3. Diagnostic & Profiling Snippet (If Telemetry is Missing)

Run these on a copy of a real mirror file. Find the path under `URL.cachesDirectory/PelagicaMirror/<profile-uuid>.sqlite`.

Check live settings:

```sql
PRAGMA journal_mode;
PRAGMA synchronous;
PRAGMA mmap_size;
PRAGMA page_count;
PRAGMA freelist_count;
```

Check the plans for the main queries:

```sql
EXPLAIN QUERY PLAN
SELECT rowid, id FROM items
WHERE library_id = ? AND item_type = ? AND location_type = ?
ORDER BY sort_name, id LIMIT 60;

EXPLAIN QUERY PLAN
SELECT * FROM items
WHERE resume_rank IS NOT NULL
ORDER BY resume_rank ASC, id LIMIT 20;

EXPLAIN QUERY PLAN
SELECT item_id FROM collection_members
WHERE collection_id = ?
ORDER BY sort_index, item_id;

EXPLAIN QUERY PLAN
SELECT id, played, playback_position_ticks FROM items
WHERE item_type IN ('Movie', 'Episode');
```

Check row sizes and blob cost:

```sql
SELECT COUNT(*) AS rows,
       SUM(length(dto)) / 1024 / 1024 AS dto_mb,
       SUM(length(dto)) / MAX(COUNT(*), 1) AS avg_dto_bytes
FROM items;

SELECT AVG(length(dto)) AS avg_dto
FROM items
WHERE library_id = ?;
```

Update planner statistics after a sync, then re-check the plans:

```sql
PRAGMA optimize;
ANALYZE;
```

To time a write batch in the simulator, use Instruments with the Time Profiler and Allocations templates. Select the Pelagica process. Record one full resync and one favorites sync. Look for time in `MirrorDatabase` and in GRDB, and for peak memory during prune and delete.
