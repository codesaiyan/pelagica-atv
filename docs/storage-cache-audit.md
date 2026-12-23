# Storage and Cache Audit

Audit date: 2026-12-22
Scope: mirror database, ShelfCache, HTTP cache, image cache, trickplay cache
Method: static review plus a copied simulator mirror (schema v3, 7,155 items, 11,018 collection members)

## Fixed in this pass

### Mirror DTO copies user-data columns

The mirror DTO repeated user data that already lives in `items` columns as a
read overlay for `MirrorRows`. Stripping the unused fields saves 1,296,181 bytes
on the copied mirror. The stored DTO keeps only `isLikes`, `playedPercentage`,
`rating`, and a `key` that differs from the id. The upsert unchanged guard now
compares the user-data columns directly, so a watch-state change still updates
the row even when the stored DTO is the same.

### ShelfCache detail files were write-only

`ItemDetailModel.loadFullItem` saved the full DTO for every successful detail
load, but read it only when the mirror had no item. It now saves the detail
cache only when the mirror had no item. Synced detail pages no longer create
unused cache files.

### Oversized ShelfCache writes

`ShelfCache` enforced its 2 MB limit only on read. Large rows were encoded,
written, and then ignored. `saveJSON` now removes the stale file and skips the
write when the encoded data is above the limit.

### Library page lookups

`MirrorDatabase.libraryPage` checked one to three metadata keys in separate
reads, then read items in another read. It now reads metadata and page items in
one read transaction. The pure `MirrorLibraryPagePlan` builder is unchanged.

### Library reconcile lookups

`reconcileLibrary` read item count and newest `date_created` in two separate
queries. `MirrorDatabase.libraryStats` now returns both in one query.

## Fixed in the follow-up pass

### Unused `items` columns

Seventeen columns were written on every upsert and never read from SQL or rows:
`name`, `production_year`, `premiere_date`, `primary_tag`, `backdrop_tag`,
`thumb_tag`, `logo_tag`, `series_primary_tag`, `parent_backdrop_item_id`,
`parent_backdrop_tag`, `parent_thumb_item_id`, `parent_thumb_tag`, `overview`,
`is_virtual`, `series_name`, `series_status` and `path`. They took 2,383,113
bytes on the copied mirror. The DTO still carries these values for UI use.
Schema version is now 5 and the columns are removed from the table, upsert,
bindings and record copies. Existing mirrors reset once and resync. The used
`location_type` column stays.

### Trickplay HTTP cache duplicate

`HTTPCaching` keeps up to 10 MB memory and 50 MB disk of server answers.
Trickplay sprites now use their own ephemeral session with no URL cache. They
still reuse connections, but they live only in the player's 24 MB byte budget
instead of also filling the shared answer cache.

### ShelfCache retention and disk usage

`ShelfCache` now keeps at most 10 files and 10 MB total. The oldest files are
removed first. The Settings cache row includes `ShelfCache.diskUsage()` along
with HTTP cache, image cache and mirror database bytes.

### Eager track fetch after MediaSources trim

Page load, playback end, watch-state reload and episode focus now apply track
lists only when the media already carries `MediaSources`. They do not call
`getItem` for a mirror item. A `Tracks` button appears when options are not
loaded and fetches on request.

## Detail lookup and cast pass

- Cast lists are stored in the `item_cast` table: person id, name, role, image
  tag and sort order. The stored DTO strips `people`. Detail reads attach the
  cast list from the table. A marker row records that cast was loaded, so an
  empty cast does not refetch.
- Mirror sync requests the `people` field on every item and refreshes cast rows
  when it upserts a changed item. Item deletes and prunes remove cast rows.
- A mirror item detail page opens without a `getItem` call. It uses mirror data
  and `item_cast`, so cast and basic details are instant and offline.
- Person detail data still loads by API when a cast member is opened.
- Media sources stay out of the mirror. The Tracks button loads them by API on
  demand. Episode focus no longer fetches tracks.
- A detail page calls `getItem` when the mirror row is missing or its cast was
  not loaded. The response is written to the mirror items and cast table, so the
  next visit reads it locally.
- Series seasons and episodes read the mirror first. Similar items use a
  one-hour ShelfCache entry with stale fallback on API failure.

## Verification

Focused tests: 97 tests in 18 suites passed. SwiftLint reported 0 violations on
changed files. Full lint has one pre-existing `Strings.swift` type-body warning.
No app-level timing or runtime profiling was done.
