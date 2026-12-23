# Mirror Database Audit

Audit date: 2026-12-21
Updated: 2026-12-22
Rechecked: 2026-12-22 against `3f720b6`
Scope: `Pelagica/Shared/Mirror/` and the SQLite mirror schema
Method: static code review before and after fixes

This audit covers the mirror schema, indexes, read and write paths, storage choices, and database file lifecycle safety. It does not measure runtime timings. The original audit changed no code; fixes were applied later. UI and player runtime findings live in `docs/runtime-audit.md`.

## Status

Fixed on 2026-12-22:

- Findings 1 and 5: prune, delete and view replace read only IDs and delete set-wise.
  `removeItems` walks only new IDs per pass.
- Finding 3: `MirrorDatabase` counts in-flight calls. `stop` waits for tasks and
  calls before file removal.
- Finding 4: `setCollectionMembers` skips unchanged lists and writes only the delta.
- Finding 8: Resume index fixed, `season_id` and `collection_members(item_id)`
  indexes added, deferred index check covers every expected name, and old index
  names drop on open. `idx_items_next_up_series(series_id, next_up_rank, id)`
  removes the `nextEpisode` sort. Phase 2 added `idx_items_episode_progress` and
  `idx_items_grid_progress` after the real mirror plan showed index wins.
- Finding 9: `PRAGMA optimize` and a passive WAL checkpoint run after sync and
  on stop, only while the app is active.
- Phase 1 findings 2, 6, 12, 15, 16, 18, 21 and 22 are fixed. The upsert is one
  guarded statement with `RETURNING`. JSON encoders and decoders are shared per
  page or query. Batch writes use temp tables or chunked inserts. Unchanged
  views, metadata and ranks are skipped. `pruneLibrary` deletes in SQL from a
  temp kept-ID table, and delete chunks use 400 IDs.
- Phase 2 findings 7, 8 and 11 are fixed. `localLeafState` streams rows with a
  covering partial index. The TV progress and sparse grid partial indexes are
  deferred on existing mirrors. Box-set paging uses a keyset cursor.
- Phase 3 findings 17 and 20 are fixed. `prepareDatabase` sets `temp_store`,
  `cache_size`, `synchronous`, `journal_size_limit` and `mmap_size` on writer
  and reader connections. Cold sync runs a passive WAL checkpoint between
  slices when the WAL is at or above 8 MiB.
- Finding 19 is partly fixed. `pauseSyncAndDrain()` waits for cancelled tasks
  and `waitUntilIdle()` on scene deactivation. No background task assertion is
  added because UIKit is not approved; suspension can still beat the drain.
- Finding 13: `MediaSources` is stripped from mirror DTO blobs and from Home
  and Library ShelfCache copies. Server responses and the single detail
  ShelfCache entry keep the full DTO. The user-state sweep updates only
  user-data columns for existing rows, so it does not encode or rewrite the
  DTO. New resume rows still insert the full DTO, without `MediaSources`.

Open: findings 10 and 19 (background assertion decision). Finding 14 is closed:
keep Jellyfin IDs as `TEXT`. Baseline measurements came from a copied simulator
mirror; no app-level before/after timings were recorded.

## 1. Executive Summary

The mirror is a disposable local cache with one SQLite file per profile. It uses WAL, a GRDB `DatabasePool`, and schema version 5. A version mismatch deletes the file and starts a full resync. The schema is reasonable for this job. The main reads are indexed well, and all database work runs on the `MirrorDatabase` actor, off the main actor.

There are no critical findings.

The largest wins are in four areas:

- Stop reading large `dto` blobs when the code only needs IDs.
- Stop doing per-row SQL work in upserts, deletes, and favorite syncs.
- Close the file-lifecycle gap, so file removal waits for every mirror caller, not only coordinator tasks.
- Add a background guard and maintenance step for sync, checkpoint, and `PRAGMA optimize`.

Fix those before adding more indexes or filter-specific indexes. Measure first with `EXPLAIN QUERY PLAN` and real library data.

Tables are `meta`, `views`, `items`, `collection_members`, and `sync_seen`. Search is server-only, so FTS5 is not used and not needed.

The 2026-12-22 GRDB recheck adds findings 15-22: per-record JSON coder allocation, user-state sweep round trips, missing `PRAGMA` tuning, no-op view, meta and rank writes, no scene-transition drain before suspension, WAL growth during a long cold sync, residual full-library ID arrays in `pruneLibrary`, and a 1,000-parameter delete chunk.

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

#### 15. Every read and write creates a new JSON encoder or decoder

- **Layer & Category:** Swift / Memory and decoding.
- **Where:** `MirrorJSON.swift`, `MirrorModels.swift`, `MirrorRows.swift`.
- **What Happens Under the Hood:** `MirrorItemRecord.init` creates a new `JSONEncoder` for every synced item and encodes the full DTO with sorted keys. `MirrorRows.item` creates a new `JSONDecoder` for every returned row and decodes the full DTO. A 500-item page pays this cost 500 times on write, and a 60-item page pays it 60 times on read.
- **Optimization Goal:** Lower RAM and CPU on sync and page reads.
- **Production-Safe Fix:** Create one encoder and decoder per page or query. Keep lightweight projections for rows that only need card fields. Measure before changing the DTO layout.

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

**Status:** Fixed. `localLeafState` streams `fetchCursor` through the covering `idx_items_leaf_state` index.

- **Layer & Category:** Database / Read scan and memory.
- **Where:** `MirrorDatabase+UserData.swift` (`localLeafState`).
- **What Happens Under the Hood:** The user-state sweep runs every 15 minutes. It reads every Movie and Episode row and builds three ID sets in memory. No index covers `item_type IN ('Movie', 'Episode')`. On a large library this is a full table scan plus large sets.
- **Optimization Goal:** Bounded read and bounded memory per sweep.
- **Production-Safe Fix:** Add a covering partial index on `(item_type, id, played, playback_position_ticks)` for Movie and Episode rows, then stream rows with `Row.fetchCursor` instead of `Row.fetchAll`. Measure memory and time on a real library first. If the sets are still large, page the sweep by `id` and compare against temporary server sets.

#### 8. Index mismatch, missing indexes, and deferred index rollout gap

**Status:** Fixed. The Resume mismatch, missing `season_id` and `collection_members(item_id)` indexes, deferred-index name check, `next_up_series` sort, TV in-progress partial index, and sparse grid index are fixed.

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
- **Production-Safe Fix:** Use `STRICT` for all tables. Use `WITHOUT ROWID` for small lookup tables. Keep rowid on `items`, because the code uses `rowid` for row identity and pagination. Set `PRAGMA auto_vacuum = INCREMENTAL` before creating tables on a new database and run `PRAGMA incremental_vacuum` in maintenance. Any schema change needs a version bump and a full resync.

#### 16. User-state sweep runs SELECT, upsert and SELECT for each record

- **Layer & Category:** Database / Query planning and write amplification.
- **Where:** `MirrorDatabase+UserData.swift` (`acceptedUserStateRecords`, `writeAcceptedUserState`).
- **What Happens Under the Hood:** The sweep reads each incoming DTO's row one at a time, runs one upsert per accepted record, then reads the row again to compare user-data columns. Large drift sets create many round trips and statements.
- **Optimization Goal:** Lower query time and write amplification during user-state sync.
- **Production-Safe Fix:** Load incoming IDs into a temp table, fetch existing rows in one query, upsert in batches, and use `RETURNING` for changed columns. Use `cachedStatement` for any repeated fixed SQL.

#### 17. `prepareDatabase` lacks common SQLite tuning

**Status:** Fixed. Writer and reader connections apply the tuning pragmas.

- **Layer & Category:** GRDB config and lifecycle.
- **Where:** `MirrorDatabase.swift` (`open`).
- **What Happens Under the Hood:** `prepareDatabase` sets only `mmap_size` for read-only connections. SQLite uses default cache size, temp storage and synchronous settings. Large sorts and temporary tables may use disk. The writer may do more sync work than needed for a disposable cache.
- **Optimization Goal:** Lower query latency and RAM spikes.
- **Production-Safe Fix:** Set `PRAGMA temp_store = MEMORY`, a measured `PRAGMA cache_size` (start with `-8000`), and `PRAGMA synchronous = NORMAL` for WAL. Measure on a real device. No foreign key constraints exist, so `foreignKeysEnabled` has no effect until foreign keys are added.

#### 18. Unchanged views, metadata and ranks are still written

- **Layer & Category:** Sync / Unnecessary work.
- **Where:** `MirrorDatabase.swift` (`replaceViews`, `setMeta`), `MirrorDatabase+Writes.swift` (`setCollectionMembers`, `upsertRanked`).
- **What Happens Under the Hood:** `replaceViews` upserts every view row even when `previous == views`. `setCollectionMembers` always writes the `boxset_synced` meta row. `upsertRanked` resets all ranks and rewrites every record with `skipUnchanged: false`. `setMeta` always writes. These writes grow the WAL and can bump change revisions without new data.
- **Optimization Goal:** Lower disk writes and UI refresh noise.
- **Production-Safe Fix:** Skip the view upsert loop when `changed` is false. Write the box-set meta row only when members changed. Compare old and new ranks and update only changed rows. Make `setMeta` a no-op when the stored value already matches.

#### 19. `pauseSync` does not wait for in-flight writes before suspension

**Status:** Partly fixed. `pauseSyncAndDrain()` waits for cancelled tasks and database idle. The UIKit background task assertion is not added, so the suspension risk remains.

- **Layer & Category:** GRDB config and lifecycle.
- **Where:** `MirrorCoordinator.swift` (`pauseSync`), `MainView.swift` (`scenePhase`).
- **What Happens Under the Hood:** `MainView` calls `pauseSync()` when the scene leaves active. `pauseSync` cancels tasks but does not wait for an active write transaction or maintenance call. If tvOS suspends the app during that write, the app can be stopped with an open SQLite file lock (`0xdead10cc`). Short transactions and `stop()` waiting on idle reduce the risk, but the risk remains.
- **Optimization Goal:** Prevent background suspension crashes.
- **Production-Safe Fix:** Drain the sync task and wait for database idle during scene deactivation. If the drain can take time, wrap it in a background task assertion. A UIKit exception in `AGENTS.md` is needed for that assertion.

#### 20. WAL can grow during a long cold sync

**Status:** Fixed. `journal_size_limit` is set and cold slices checkpoint the WAL outside a write transaction when it passes the threshold.

- **Layer & Category:** GRDB config and lifecycle.
- **Where:** `MirrorCoordinator.swift` (`runSync`), `MirrorDatabase.swift` (`runMaintenance`).
- **What Happens Under the Hood:** A passive checkpoint and `PRAGMA optimize` run only after a full sync finishes or when stopping. A cold sync with many slices can grow the WAL for a long time before that checkpoint runs.
- **Optimization Goal:** Bound disk use during cold sync.
- **Production-Safe Fix:** Set `PRAGMA journal_size_limit = 8388608` and run a passive checkpoint between cold slices or when the WAL grows past a threshold. Do not checkpoint inside a write transaction.

### [LOW]

#### 11. Offset pagination and extra round trips

**Status:** Fixed for box-set paging. `boxSetItems` uses an item-ID keyset cursor and the covering `idx_collection_members_sorted` index.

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

**Status:** Fixed for stored DTO size and write cost. Layout decision: strip `MediaSources` from mirror DTO blobs and from Home and Library ShelfCache copies. Keep the full DTO in server responses and the single detail ShelfCache entry. The mirror blob also strips user-data fields that are already columns and keeps only `isLikes`, `playedPercentage`, `rating` and a differing `key`; the upsert guard compares the user-data columns. On the copied mirror, 7,155 rows used 27,294,976 bytes (average 3,815 per row), `MediaSources` was 13.8 MB (50.6%), and redundant user data was 1.3 MB. Detail tracks and version labels can use the server `getItem` response, or fetch on demand when the dropdown opens. Existing mirror rows keep the old blob until a later sync rewrites them. Existing rows in the user-state sweep now update only user-data columns and `updated_at`. New resume rows still insert the full DTO. See `docs/storage-cache-audit.md`.

- **Layer & Category:** Database / Storage.
- **Where:** `MirrorModels.swift`, `MirrorRows.swift`.
- **What Happens Under the Hood:** The JSON `dto` repeats `name`, `sort_name`, `overview`, `path`, image tags, and more. It is likely the largest storage and write cost. The user-state sweep still rewrites the DTO. Live WebSocket updates and local writes change only user-data columns.
- **Optimization Goal:** Less storage and less write cost.
- **Production-Safe Fix:** Do not rewrite the DTO for user-data-only changes. Consider moving rarely used fields to a sidecar `item_details` table or trimming unused fields. Measure file size and write time first.

#### 14. ID fields stay as `TEXT`

**Status:** Closed. Keep `TEXT`. Do not add internal integer keys.

- **Layer & Category:** Database / Key design.
- **Where:** All mirror tables.
- **What Happens Under the Hood:** Jellyfin IDs are 32-character hex GUIDs, which are 128-bit values. SQLite `INTEGER` is signed 64-bit, and `BIGINT` uses the same storage. A 128-bit ID cannot fit without truncation or hashing.
- **Optimization Goal:** Keep IDs correct without a schema redesign.
- **Production-Safe Fix:** Keep the Jellyfin ID fields as `TEXT`. No change.

#### 21. `pruneLibrary` builds full-library ID arrays in Swift

- **Layer & Category:** Database / Memory and pagination.
- **Where:** `MirrorDatabase+Writes.swift` (`pruneLibrary`).
- **What Happens Under the Hood:** `pruneLibrary` reads `rowid, id` for every row in a library into a Swift array, then builds a delete-ID array for `deleteItems`. The DTO is no longer loaded, so the old large read is fixed. Huge libraries still create large ID arrays.
- **Optimization Goal:** Lower RAM spikes during prune.
- **Production-Safe Fix:** Load kept IDs into a temp table and delete in SQL, or stream rows with a cursor and delete in batches.

#### 22. `deleteItems` can bind up to 1,000 parameters per chunk

- **Layer & Category:** Database / Query bounds.
- **Where:** `MirrorDatabaseSQL.swift` (`deleteItems`).
- **What Happens Under the Hood:** `deleteItems` chunks IDs by 500, then binds the same list twice in the `collection_members` delete. Modern SQLite allows far more than 999 parameters, but older SQLite builds can fail.
- **Optimization Goal:** Avoid query build failures on older SQLite.
- **Production-Safe Fix:** Use chunk size 400, or delete through a temp table.

## Index review

Good matches:

- `idx_items_grid` matches library page filtering and sort order.
- `idx_items_favorite` partial index matches favorites.
- `idx_items_next_up` partial index matches Next Up.
- `idx_items_latest` matches the Home latest row.
- `idx_items_browse` and `idx_items_series` match parent and child lookups.

See finding 8 for the remaining TV in-progress partial index and sparse grid filters.

## Search and FTS5

Search is server-only. The old FTS table is dropped on open, and the schema does not need FTS5. Keep it that way unless offline search is added later.

## Implementation Plan

The work is split into 5 phases. Make one commit per phase. Run focused tests and SwiftLint before each commit. Finding 14 is closed: ID columns stay `TEXT`, and no phase adds integer keys.

### Phase 1: Baseline and safe write-path fixes

**Status:** Done on 2026-12-22.

- Copy a real profile mirror for diagnostics. If none exists, use a large test database and say so.
- Record `EXPLAIN QUERY PLAN`, timings, DB size, DTO size, WAL size, page count and freelist count.
- Run the existing mirror tests as the baseline.
- Finding 15: make one JSON encoder and decoder per page or query.
- Finding 2: replace the SELECT plus UPSERT with one guarded UPSERT and `RETURNING`.
- Findings 6, 12 and 16: batch favorites, `sync_seen`, user-data events and user-state sweep writes. Use temp tables, chunked inserts and `cachedStatement` where useful.
- Findings 18, 21 and 22: skip unchanged views, metadata and ranks; make `pruneLibrary` use a temp table or cursor; lower delete chunks to 400.
- Add focused tests for changed, unchanged, stale, empty and large-batch cases.
- Measure before and after. Keep a fix only if it helps or is neutral.

Baseline from a copied simulator mirror (schema v3): 7,143 items, 47 views,
11,027 collection members, 214 meta keys, 42,213,376 bytes DB, 263,712 bytes
WAL before copy, 10,306 pages of 4,096 bytes, 76 freelist pages, and
27,239,171 bytes of DTO blobs. `journal_mode=wal`, `synchronous=1`. Existing
mirror tests: 27 passed. `EXPLAIN QUERY PLAN` showed favorites scans
`idx_items_favorite`, `sync_seen` uses its covering autoindex, prune scans
`idx_items_grid`, and `localLeafState` full-scans `items`.

Phase 1 verification: 35 tests in 7 mirror suites pass, SwiftLint reports 0
violations on the changed files, and the app builds, installs and launches on
the booted simulator. No schema change, so DB size is unchanged. No app-level
before/after timing was recorded; measure it in Phase 5.

### Phase 2: Index and query fixes

**Status:** Done on 2026-12-22.

- Finding 7: add the covering partial index for Movie and Episode rows. Stream `localLeafState` with `fetchCursor`.
- Finding 8: add the TV in-progress partial index and sparse grid index only if the real plan shows a scan win.
- Add new deferred index names to `deferredIndexNames`, so existing v3 mirrors pick them up.
- Finding 11: change box-set paging from `OFFSET` to a keyset cursor. Update callers and tests, including first page, middle page and end page.
- Check write cost from extra indexes after each full sync.

Real mirror plan checks before the indexes: `localLeafState` was `SCAN items`;
TV in-progress used `idx_items_series`; movie in-progress used `idx_items_grid`.
After adding the deferred indexes, the plans used `idx_items_leaf_state` as a
covering index, `idx_items_episode_progress`, and `idx_items_grid_progress`.
Keyset paging used `idx_collection_members_sorted` as a covering index with no
`OFFSET`. On the copied mirror, the new indexes took 380,928 bytes for
`idx_items_leaf_state`, 4,096 bytes for `idx_items_episode_progress`, and 4,096
bytes for `idx_items_grid_progress`. Full-sync write cost was not measured at
app level; the leaf index covers every Movie and Episode row, so check write
cost in Phase 5.

Phase 2 verification: 45 tests in 10 suites pass, SwiftLint reports 0
violations on the changed files, and the app builds, installs and launches on
the booted simulator. Box-set paging tests cover first, middle, end and empty
pages.

### Phase 3: Config, WAL and lifecycle

**Status:** Done on 2026-12-22, except the UIKit background assertion for finding 19.

- Finding 17: set `temp_store`, `cache_size` and `synchronous` in `prepareDatabase`. Measure cache size on a simulator or device.
- Finding 20: add `journal_size_limit` and a passive checkpoint between cold slices or over a WAL threshold. Never checkpoint inside a write transaction.
- Finding 19: add a `pauseSyncAndDrain()` path that waits for tasks and `waitUntilIdle()`. Use a background task assertion if the drain can be slow. This needs UIKit approval and an `AGENTS.md` exception. If not approved, document the remaining risk.

On the booted tvOS simulator, writer and reader connections returned
`temp_store=2`, `cache_size=-8000`, `synchronous=1`,
`journal_size_limit=8388608` and `mmap_size=20971520`. The requested mmap size
of 134,217,728 was clamped by SQLite to 20 MiB. `cache_size=-8000` is about
7.8 MiB per connection, so one writer and four readers cap at about 39 MiB if
all fill. Actual resident memory was not measured. Cold slices call
`checkpointIfWALExceedsLimit()` before the next slice; it skips checkpointing
below 8 MiB and uses `PRAGMA wal_checkpoint(PASSIVE)` outside a transaction.
The `pauseSyncAndDrain()` path is wired to scene deactivation and waits for
cancelled sync, next-up, cold-slice, view-refresh and event tasks, then
`waitUntilIdle()`. Without a UIKit background task assertion, tvOS can still
suspend before the drain ends; that risk remains.

Phase 3 verification: 59 tests in 13 suites pass, including pragma checks on
writer and reader connections, WAL threshold checkpoint tests, and
`pauseSyncAndDrain()` tests for task and database idle waits.

### Phase 4: Schema version bump

- Do this once, after all schema decisions are made, because a version bump deletes and resyncs every mirror.
- Finding 10: add `STRICT` to all tables, `WITHOUT ROWID` to `meta`, `views`, `collection_members` and `sync_seen`, and `auto_vacuum = INCREMENTAL`. Run `incremental_vacuum` in maintenance.
- Keep all Jellyfin ID columns as `TEXT` (finding 14).
- DTO layout decision (finding 13): strip `MediaSources` from stored mirror blobs and row/page ShelfCache copies. The sweep rewrite is fixed without a schema bump.
- Add schema tests: open a v3 file, verify the resync path, verify pragmas, verify all indexes, and verify a fresh database.

### Phase 5: Final verification

- Run all mirror database, sync, user-state and coordinator tests.
- Run SwiftLint on changed files.
- Build, install and launch on the booted simulator.
- Run one full resync and one favorites sync. Compare size, WAL, memory and timings against Phase 1.
- Update `docs/mirror-database-audit.md`: mark fixed findings, record measurements and note any open decisions.

### Blockers

- Phase 1 can start without real library data. Keep changes small and testable.
- Phase 2 index choices and schema decisions need real measurements first.
- Finding 19 needs a product decision about UIKit use.
- Finding 14 is closed: keep `TEXT` IDs.

UI, player and background sync lifecycle findings are outside this database audit. See `docs/runtime-audit.md`.

## Verification gaps

- No real Jellyfin library measurements were taken.
- Only synthetic 5,000 item mirror `EXPLAIN QUERY PLAN` output was checked.
- No runtime profiling of mirror operations was done.
- No simulator or device test of mirror flows was run.
- Fixes were applied after the original audit; this recheck is static only.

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
