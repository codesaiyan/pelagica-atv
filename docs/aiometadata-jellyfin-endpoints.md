# AIOMetadata Jellyfin Server: Endpoints, Logic and Pelagica Audit

Date: 2026-12-23
Source: `aiometadata` repository, `addon/lib/jellyfin/` (main router `index.ts`, 5,335 lines)
Spec: `jellyfin-openapi-stable.json` (Jellyfin API 12.4.0)
Scope: Every route the AIOMetadata Jellyfin-compatible server exposes, the logic behind it, and how Pelagica calls it.
Status: route reference and audit. The app uses AIOMetadata routes through `Paths+AIOMetadata.swift`; the call audit below describes the call sites before that migration and the follow-up network-load reductions.

Pelagica targets the AIOMetadata Jellyfin server. Prefer these endpoints when they help the app. Standard Jellyfin servers are not a target. Use an AIOMetadata route in place of a standard route wherever one exists.

Paths are relative to `/jellyfin/{userUUID}` unless marked "addon admin" or "public".
The source uses `:param`; paths below use `{param}` to match the spec.
AIOMetadata is not a media server. It builds Jellyfin-shaped answers from Stremio addon catalogs, metadata providers, tracker state and its own SQLite playstate table.

## Client exposure

This table shows which endpoints are exposed for use by Jellyfin clients.

| Mark | Meaning |
| --- | --- |
| `CLIENT` | Exposed to Jellyfin clients. Standard Jellyfin API route under `/jellyfin/{userUUID}`. |
| `EXT` | Exposed to Jellyfin clients, but an AIOMetadata extension. Not part of the standard Jellyfin API. Used by AIOStreams and Pelagica clients. |
| `PROBE` | Exposed to Jellyfin clients as a stub. Answers stock client probes with empty or fixed data. |
| `WEB` | Browser page under `/jellyfin/{userUUID}`. Clients can probe it during setup, but it is not an API route. |
| `ADMIN` | Addon admin route under `/api/jellyfin/{userUUID}`. Dashboard use only. Not exposed to Jellyfin clients. |

| Section | Exposure |
| --- | --- |
| Discovery, system and branding | `CLIENT` |
| Authentication and session identity | `CLIENT`, except `ALL /` and `/web*`, which are `WEB` |
| AIOStreams extension endpoints | `EXT` |
| Addon admin routes | `ADMIN` |
| Library browsing, item detail, Continue Watching, Next Up, Upcoming, Playback, skip markers, intros, theme songs, playback reports, playlists, SyncPlay, Live TV, sessions and client settings | `CLIENT` |
| Collections write endpoints | `CLIENT` (always return 403) |
| Stub routes | `PROBE` |

## Routes outside the OpenAPI spec

Scope: Routes in the Jellyfin-compatible router that are not in the spec.

The router has 38 method and path entries outside the spec, plus 5 addon admin routes. They are not part of the OpenAPI contract. Keep them stable for existing clients. They fall into four groups:

| Group | Routes | How a client can use them |
| --- | --- | --- |
| Compatibility aliases (19) | `GET /Users/{userId}/Views`, `GET /Users/{userId}/GroupingOptions`, `POST /Users/{userId}/Configuration`, `GET /Users/{userId}/Items`, `GET /Users/{userId}/Items/Latest`, `GET /Users/{userId}/Items/Resume`, `GET /Users/{userId}/Items/Root`, `GET /Users/{userId}/Items/{itemId}`, `GET /Users/{userId}/Items/{itemId}/UserData`, `POST /Users/{userId}/Items/{itemId}/UserData`, `POST /Users/{userId}/Items/{itemId}/Rating`, `DELETE /Users/{userId}/Items/{itemId}/Rating`, `POST /Users/{userId}/PlayedItems/{itemId}`, `DELETE /Users/{userId}/PlayedItems/{itemId}`, `POST /Users/{userId}/FavoriteItems/{itemId}`, `DELETE /Users/{userId}/FavoriteItems/{itemId}`, `POST /PlayingItems/{itemId}`, `POST /PlayingItems/{itemId}/Progress`, `DELETE /PlayingItems/{itemId}` | Same handler as the canonical route. For clients that put the user ID in the path, or report playback with `PlayingItems`. |
| Jellyfin-shaped routes (9) | `GET /Users/{userId}/Images/Primary`, `GET /Users/{userId}/Images/Primary/{index}`, `POST /Items/{itemId}/ChooseFile`, `GET /Items/{itemId}/MediaSources`, `GET /Videos/{itemId}/stream/{filename}`, `GET /Videos/{itemId}/original`, `GET /Videos/{itemId}/original.{ext}`, `GET /AudioFingerprints/{itemId}`, `POST /AudioFingerprints/{itemId}` | Avatars, episode file choice, direct media source list, stream and original redirects, stored intro and credits fingerprints. |
| Extension routes (7) | `GET /AIOStreams/Users`, `POST /AIOStreams/Token`, `GET /AIOStreams/Activity`, `GET /AIOStreams/History`, `POST /AIOStreams/History/Clear`, `GET /AIOStreams/History/Export`, `POST /AIOStreams/PlayedUpTo/{itemId}` | Profile list and PIN sign-in, activity, history (list, clear, export), bulk mark-watched. Marked `EXT`. |
| Web routes (3) | `ALL /`, `ALL /web`, `ALL /web/index.html` | Redirect and HTML landing page. Clients probe `/web` during setup. Marked `WEB`. |

The 5 addon admin routes are also outside the spec and are not exposed to Jellyfin clients. See "Addon admin routes" below.

Auth note: the web routes and user avatar image routes are public. Most other Jellyfin router routes require auth. The addon admin routes require a config session or the config password.

## Calling AIOMetadata routes with the Jellyfin SwiftSDK

`JellyfinClient.send` accepts any Get `Request`. The SDK's `Paths` helpers are typed `Request` builders. A custom helper adds an AIOMetadata route and keeps the typed query.

The app does this in `Pelagica/Shared/Services/Paths+AIOMetadata.swift`:

```swift
nonisolated extension Paths {
    static func getItemMediaSources(itemID: String) -> Request<[MediaSourceInfo]> {
        Request(path: "/Items/\(itemID)/MediaSources", method: "GET", id: "GetItemMediaSources")
    }
}
```

Add AIOMetadata helpers in one file, `Paths+AIOMetadata.swift`. Example:

```swift
nonisolated extension Paths {
    static func userItems(userID: String, parameters: GetItemsParameters? = nil) -> Request<BaseItemDtoQueryResult> {
        Request(path: "/Users/\(userID)/Items", method: "GET", query: parameters?.asQuery, id: "GetItemsByUser")
    }

    static func userItem(itemID: String, userID: String) -> Request<BaseItemDto> {
        Request(path: "/Users/\(userID)/Items/\(itemID)", method: "GET", id: "GetItemByUser")
    }
}
```

`GetItemsParameters`, `GetResumeItemsParameters` and `GetUserViewsParameters` have a `public var asQuery`. A helper can reuse the typed query and change only the path.

```
client.send(Paths.xxx(...))
  └─ Request(path: ...)
       └─ JellyfinClient adds token, base URL and date decoding
```

## Common request pipeline

Every `/jellyfin/:userUUID` request passes these layers, in order:

| Layer | Logic |
| --- | --- |
| Enabled gate | If `JELLYFIN_API_ENABLED` is off (or the setting is off), every route returns 404 `Jellyfin API is disabled`. |
| CORS | Reflects `Origin`, allows credentials, all headers, `GET, POST, DELETE, OPTIONS`. `OPTIONS` returns 204. |
| Path cleanup | Strips `/emby` or `/mediabrowser` prefix and trailing slash before `?`. |
| Caching | Non-cacheable paths drop `If-None-Match` / `If-Modified-Since` and send `Cache-Control: no-store`. Artwork routes keep caching. |
| Request log | Logs slow requests (over `JELLYFIN_SLOW_REQUEST_MS`, default 1000 ms) and debug logs method, path, status, time, client. Token query values are masked. |
| JSON rewriting | Response JSON rewrites bare 32-hex IDs in ID fields (`Id`, `ItemId`, `ParentId`, `SeriesId`, `UserId`, `ServerId`, ...) to dashed GUIDs, except a media source's own `Id`, which stays bare. Arrays named `*Ids` are rewritten too. Apple TV clients get `youtube://` trailer URLs. Critic ratings may be merged into responses when one IMDb ID is asked. |
| Auth context | Attaches `userUUID`, token, authenticated flag, profile ID and scoped config. A token for a removed profile is revoked. A valid sign-in marks the configuration as recently seen (active-window bookkeeping). A token-store failure sets `authUnavailable` (causes 503, not 401). |
| Client detection | Reads `MediaBrowser`/`Emby` client info. Sets viewer scope: `Pelagica` clients get a separate watchlist (likes), `AIOStreams`/`Pelagica` clients see extension features. Can enable people in lists per client settings. |
| Auth requirement | Public routes run before auth. After auth is applied, only anonymous paths pass without a token: `GET/HEAD` on `/Items/{id}/Images/...`, `/Users/{id}/Images/...`, `/UserImage`. Everything else returns 401 `Unauthorized` (or 503 when the token store failed). |
| Profile scope | `loadConfig` loads the stored configuration and scopes it to the signed-in profile: tags, hidden tags, account owner, stream addon, skip source, watchlist services, age-rating cap, Live TV groups, viewing hours. |

### Tokens

| Item | Logic |
| --- | --- |
| Token format | 24 random bytes as hex. Stored hashed with SHA-256 in the database (`jellyfin_tokens`), never in plain text. |
| Lifetime | `JELLYFIN_TOKEN_TTL`, default 30 days of inactivity, sliding: each use extends it. Touch throttled by `JELLYFIN_TOKEN_TOUCH_INTERVAL` (1 hour). |
| Sources | `Authorization`/`X-Emby-Authorization` header `Token=`, `X-Emby-Token`, `X-MediaBrowser-Token`, `api_key`/`ApiKey` query. |
| Cache | In-memory LRU (`JELLYFIN_TOKEN_MEMORY_MAX` 5000, `JELLYFIN_TOKEN_MEMO_TTL` 60 s). Legacy Redis tokens are migrated on first use. |
| Revoke | Sign-out deletes one token. `revokeUserTokens` deletes all tokens of a config or profile. |
| 401 vs 503 | Missing/bad token -> 401. Token store error -> 503, so clients do not drop their sign-in on a temporary fault. |

### Profiles and scoping

- The main user is the configuration itself (`profileId = null`, user ID = server ID). Extra users come from `jellyfinUsers` cards.
- `jellyfinUserName` or `addonName` names the main user.
- Each profile has: tags (catalog/collection/search scoping), hidden tags, handoff names (for AIOStreams viewers), shares-history flag (`trackers: true`), tracker source, skip source, watchlist services, stream URL, Continue Watching art source, PIN hash, Live TV picks, viewing hours, download permission.
- A profile that does not share history (and has no accounts of its own) gets an empty `jellyfinAccounts`, so nothing reads or writes the owner's trackers.
- `userFor` builds the Jellyfin `UserDto` with public policy and stored user configuration. Live TV access is forced false in `/Users/Public`.
- Age-rating cap from the profile tags filters items (`keepsUnderProfileCap`) and is applied again on browse, search, shelves and direct item opens.
- Playing with a PIN: switching to a profile with a PIN asks for it each time (Quick Connect approval or `/AIOStreams/Token`). `splitSecret` accepts `password|pin` style combined secrets (pin split from password in `AuthenticateByName`).

## Discovery, system and branding (`CLIENT`)

| Endpoint | Business logic |
| --- | --- |
| `GET /System/Info/Public` | Public. Returns the server identity: `Id` = normalised config UUID, name `AIOMetadata`, version `12.1.0`, `ProductName: Jellyfin Server`, plus an `aiostreams` extension block (logo URL, configure URL, feature flags, version). Never touches storage. |
| `GET /System/Info` | Authenticated. Same as public plus filesystem-shaped fields (paths, architecture, etc.). |
| `ALL /System/Ping` | Returns the server name string. |
| `GET /GetUtcTime` | Public. Returns receive/send timestamps for clock sync (used by SyncPlay). |
| `GET /System/Endpoint` | Returns `{IsLocal: false, IsInNetwork: false}`. |
| `GET /System/Configuration` | Returns `{EnableMetrics: false, ServerName}`. |
| `GET /QuickConnect/Enabled` | Always `true`. |
| `POST /QuickConnect/Initiate` | Login rate-limited. Makes a 6-digit numeric code (retry up to 5 times for uniqueness) and a 32-byte hex secret. Stores both with TTL `JELLYFIN_QUICK_CONNECT_TTL` (600 s) in Redis (memory fallback). Records client device/app info. Returns code, secret, device info, `Authenticated: false`. |
| `GET /QuickConnect/Connect` | Looks up by `secret` for this config. 404 if unknown; else returns the request state. |
| `POST /QuickConnect/Authorize` | Authenticated. Chooses the profile from `userId` query or the session profile. If it switches to another PIN-protected profile, returns 403. Authorises the 6-digit `code` (only digits, length 6) for that profile. 404 if unknown; else `true`. |
| `GET /Branding/Configuration` | Returns `CustomCss` from `JELLYFIN_CUSTOM_CSS`, no login disclaimer, no splashscreen. |
| `GET /Branding/Splashscreen` | Always 404. |
| `GET /Branding/Css` and `/Branding/Css.css` | Serves the custom CSS as `text/css`. Must answer before sign-in. |
| `GET /Users/Public` | Public. Lists profiles (live TV hidden) as `UserDto` objects. Unknown config returns `[]`. |
| `GET /Users` | Authenticated. Lists every profile of the config. |
| `GET /Users/Me` | Returns the session profile (or profile named by `userId`) with stored user configuration. |
| `GET /Users/{userId}` | Same handler as `/Users/Me`. |
| `POST /Users/{userId}/Configuration`, `POST /Users/Configuration` | Saves the raw body as the profile's user configuration (`user-configuration` preference) and clears the settings cache. Returns 204. |
| `GET /Users/{userId}/Views`, `GET /UserViews` | Returns a paged list of library views: catalogs in config order, collections as box-set libraries, playlist folder when the user has playlists, Live TV view when enabled and the profile has live channels. |
| `GET /Library/MediaFolders` | Same as views without Live TV. |
| `GET /Library/VirtualFolders` | Maps the views to Jellyfin virtual folder entries (name, path, collection type, item id). |
| `GET /UserViews/GroupingOptions`, `GET /Users/{userId}/GroupingOptions` | Returns `{Name, Id}` for each view. |
| `GET /Localization/Options` | Static `[{Name: 'English', Value: 'en-US'}]`. |
| `GET /Localization/Cultures`, `/Countries`, `/ParentalRatings` | Empty arrays. |

## Authentication and session identity (`CLIENT`, except the two `WEB` rows below)

| Endpoint | Business logic |
| --- | --- |
| `POST /Users/AuthenticateByName` | Rate-limited. Reads `Pw`/`pw`/`Password`. Tries `splitSecret` candidates: first against `database.verifyUserAndGetConfig` (the configuration password), then against the separate `jellyfinAppPassword` (constant-time compare). 401 `Invalid username or password` if neither matches. Resolves the profile by `Username`, falling back to the main user. Checks the profile PIN when present (401 `PIN required`). On success mints a token and returns `{User, SessionInfo, AccessToken, ServerId}`. |
| `POST /Users/AuthenticateWithQuickConnect` | Rate-limited. Claims the approved Quick Connect secret (single use: deletes secret and code). 401 if not approved or config unknown. Signs in as the profile recorded at approval. |
| `POST /Sessions/Logout` | If signed in, leaves the SyncPlay group first. Revokes the token. Returns 204. |
| `ALL /` (`WEB`) | 302 to `{baseUrl}/web/`. |
| `ALL /web`, `/web/index.html` (`WEB`) | Public HTML landing page explaining the address is a Jellyfin-compatible API, with the server URL. |

## AIOStreams extension endpoints (inside the Jellyfin router, authenticated) (`EXT`)

| Endpoint | Business logic |
| --- | --- |
| `GET /AIOStreams/Users` | Lists profiles as `{user, avatar, hidden: false, needs}`. `needs` is `'pin'` when the profile has a PIN. |
| `POST /AIOStreams/Token` | Rate-limited. Reads `UserId` (Jellyfin user id) and optional `Pw`. 404 if the user id matches no profile. If the profile has a PIN, validates it (401). Then signs in that profile like `AuthenticateByName`. |
| `GET /AIOStreams/Activity` | Returns `{users, sessions}`. Visible users depend on the caller: a profile-scoped caller sees only itself; the main user sees everyone. Each user row has DTO, avatar, lock flag (PIN), `historyOf` id (main user id if the profile shares history), and counts (played, movies, episodes, inProgress, favorites, lastAt) when the profile owns its history. `sessions` come from live playing sessions, only for an unrestricted caller. |
| `GET /AIOStreams/History` | Paged history `{items, cursor}`. Caller scope: profile callers see themselves, main sees all. Optional `userId` (404 if unknown), `limit` 1..200 (default 50), `cursor`, `source=local` (only local rows). Groups spellings of one play via aliases; each entry has owner `userId`, `kind` (movie/episode), `favorite: false`, play data and built `item`. Cursor pages skip up to 20 empty pages. |
| `POST /AIOStreams/History/Clear` | Body `userId` and optional `itemKeys` (array of 1..1000 non-empty strings, keys joined by `\|`). 404 unknown user, 400 bad body. Clears all rows of that user or only the named items, invalidates the resume cache. Local only: trackers can write rows back on next sync. Returns `{cleared}`. |
| `GET /AIOStreams/History/Export` | Streams a JSON attachment `watch-history-{first 8 chars of UUID}.json` for owned profiles only. Writes `exportedAt`, `users` metadata, then `rows` in pages of 1000 straight from playstate, so large history is never held whole. |
| `POST /AIOStreams/PlayedUpTo/{itemId}` | Only for an episode id (404 otherwise). Marks the episode and every aired episode before it in its series as played (specials left out). Returns 204. |

## Addon admin routes (`/api/jellyfin/{userUUID}/...`) (`ADMIN` — not exposed to Jellyfin clients)

These are outside the Jellyfin router. They are used by the AIOMetadata dashboard, not by Jellyfin clients. They share the enabled gate and login rate limit. A request must hold a config session or send the configuration `password` in the body, not a Jellyfin client token.

| Endpoint | Business logic |
| --- | --- |
| `POST .../quick-connect/approve` | Reads `code` and optional `profile`. Approves the pending Quick Connect request for that profile. Returns `{approved: true, device, app, profile}`; 404 when the code is unknown or expired. |
| `POST .../played-thresholds` | Returns `{serverDefault, profiles: [{profile, percent}]}` with the stored per-profile watched threshold. |
| `POST .../played-threshold` | Reads optional `profile` and `percent`. `percent` null clears the override; otherwise 50..100 or 400. Rejects an unknown profile id (404, save the config first). Saves the threshold and returns `{profile, percent}`. |
| `POST .../forget-imported` | Reads optional `profile`. Removes imported playstate rows for that profile. Returns `{removed}`. |
| `POST .../import-watchlist` | Reads optional `profile` and `services` (must be known watchlist services, else 400). Copies the services' watchlists into the server's own watchlist. 409 if none of the picked services is connected in the saved config. Returns the import result. |

## Item identity and item building

Jellyfin IDs are opaque values encoded from Stremio-side descriptors. The codec (`idsCodec.ts`) packs movie/series/season/episode into hex GUIDs (version 1 prefix byte `0xa1`) and hashes other kinds (`0xb2`: view, genre, person, studio, collection, boxset, marker, playlist, playlists, channel, livetv). Some IDs can be hashed to a deterministic 32-hex value; the id table resolves them back to descriptors. This lets any route decode an ID a client kept across restarts.

| Descriptor | Meaning |
| --- | --- |
| `movie`, `series`, `season`, `episode` | Stremio meta type (`movie`, `series`, `anime`, `anime.movie`, `anime.series`, ...), meta id, and season/episode numbers. |
| `view` | A catalog library, by catalog type and id. |
| `genre`, `studio`, `person` | Filter or person page targets. Person carries a name key, optional source (`tmdb`, `tvdb`) and numeric id. |
| `collection`, `boxset` | A collection built in the configuration and one folder tile inside it. |
| `marker` | A version-picker entry that resolves an item's streams on demand. |
| `playlist`, `playlists` | A user playlist and the playlist folder. |
| `channel`, `program`, `genre`, `livetv` | Live TV channel, programme, channel group and the Live TV root view. |
| `movie` with `tvdbc:` prefix | A TMDB collection presented as a set of movies. |

Item building (`metaToBaseItem`) converts a catalog/meta object into a Jellyfin `BaseItemDto`: name, sort name, year, overview, poster/backdrop/logo tags, ratings, provider IDs, genres, studios, runtime, and placeholder user data. Art is remembered per ID, because clients can request images long after an item was built. `applyWatchedState` overlays `Played`, `PlaybackPositionTicks`, `PlayedPercentage`, `LastPlayedDate`, `IsFavorite`, `Likes` and `PlayCount` from the tracker snapshot, playstate table and watchlist.

## Library browsing: `GET /Items` and `GET /Users/{userId}/Items` (`CLIENT`)

Same handler. Query: `StartIndex` (>= 0, default 0), `Limit` (1..500, default 100), `ParentId`, `Recursive`, `IncludeItemTypes`, `ExcludeItemTypes`, `MediaTypes`, `Genres` / `GenreIds`, `PersonIds`, `PersonTypes`, `OfficialRatings`, `Years`, `Tags`, `Studios`, `MinPremiereDate`, `MaxPremiereDate`, `Filters`, `IsPlayed`, `SearchTerm`, `Ids`, `SortBy`, `SortOrder`, `ProviderIds`. Case-insensitive spelling accepted.

The handler chooses one behavior in this order:

| Condition | Business logic |
| --- | --- |
| Parent is the Live TV root | Empty list. |
| `ProviderIds` present (IMDb/TMDB/TVDB) | Builds titles directly from the provider ids instead of walking catalogs. Resolves a bare IMDb id to its movie/series kinds through TMDB (cached 1 day). Applies `IncludeItemTypes`, `Filters` (`IsPlayed`, `IsUnplayed`, `IsResumable`), deduplicates by item id, keeps one title per numeric id when both Movie and Series were asked, then applies the age cap. |
| Playlist listing (`ParentId` is the playlist folder or a playlist, or `IncludeItemTypes=Playlist` with no parent/search/ids) | Delegated to the playlist listing handler (see Playlists). |
| Favourites request (`Filters`/favourite flags) and parent is not a catalog view | Returns the watchlist newest first, filtered by `IncludeItemTypes`. Server-only watchlists use local rows; otherwise merged tracker watchlist entries. Applies watched state and returns `WatchlistComplete`. |
| `Filters` includes `Dislikes` or `Rated` | Lists dropped shows (`Likes: false`) or rated titles, filtered by types, applying the age cap and watched state. |
| No parent, wants `Episode` (and optionally `Movie`), and `MinPremiereDate`/`MaxPremiereDate` present | Calendar query. Clamped to `JELLYFIN_CALENDAR_PAST_DAYS` (75) back and `JELLYFIN_CALENDAR_FUTURE_DAYS` (365) ahead. Returns episodes (plus watchlist films when `Movie` is also asked) in a date range, from the same held calendar as `/Shows/Upcoming`. Default page size 500 when `Limit` is absent. |
| `Filters` includes `IsPlayed` or `IsPlayed=true`, no parent | Played history listing: tracker watched history plus local played rows (spellings grouped), plus finished series when `Series` is asked. Sorted newest played first. `Limit=0` returns only the total count. Builds items for the page, applies watched state, keeps `Played` items and the age cap. |
| `SearchTerm` | Live search first; if it returns only live items, answer with those. Otherwise people matching the term plus title search across searchable catalogs (rank-interleaved, deduped by id and by `name\|year\|type`), plus live results. Watched state applied. Total = people + titles + live. |
| `Ids` present | Items by id in the requested order (same builder as single item, without watched overlay then once for the list). |
| No parent, resumable request | Calls the Resume handler (see Continue Watching). |
| No parent, `Years` or `Studios` only, no other filters | TMDB year/studio provider listing when a TMDB key exists; provider failure returns 503 (without a key it falls back to catalog walk). |
| No parent, `Recursive` false/absent | Returns the view list (libraries plus playlist and Live TV folders) paged. |
| No parent, recursive, `BoxSet` wanted | Returns all box sets from configured collections. |
| No parent, recursive otherwise | Walks browsable catalogs in config order (excluding catalogs that require a genre; filtering by Movie/Series catalog type). Applies tags, genre/rating/year/studio/tag filters, exclusion of title ids, sorting and offset across catalogs. `ANIME` tag narrows to anime catalogs. Filters that hit the read budget set `FilterComplete: false` and keep the row open. |
| Parent is a series or season | Builds seasons (or episodes when parent is a season, or `Recursive=true` with `Episode`). Supports played/unplayed filters, sort, pagination. Episodes across a series are used by clients to find the last played. |
| Parent is a collection | Lists the collection's box sets. |
| Parent is a box set folder | Lists child folders first, then member titles (deduplicated, genre and filters applied, paged). A `BoxSet`-only request returns only folders. |
| Parent is a `tvdbc:` movie id | Lists the TMDB collection's member movies. |
| Parent is a catalog view | Valid view and type check (a `BoxSet` ask only opens a box-set catalog). Applies a catalog's default genre when needed; a catalog requiring a genre returns empty without one. Reads the catalog window (page cap `JELLYFIN_LIST_PAGE_MAX`, default 50, when a huge page is asked), applies played/favourite/resumable picks, fixed include-type rules, landscape shaping, dedupe, watched state. |

Exclusions (`ExcludeItemTypes`, `MediaTypes`) first check whether any video kind survives; if none does, the answer is empty instead of reusing titles under the wrong heading. Multiple genres are not supported by the catalog protocol: only the first genre is passed.

## Item detail and helpers (`CLIENT`)

| Endpoint | Business logic |
| --- | --- |
| `GET /Items/{itemId}`, `GET /Users/{userId}/Items/{itemId}` | Single item resolver. Live channel/programme -> live item handler. Playlist/folder -> playlist item. Person -> person item. Studio -> named studio. Episode -> resolves the series meta, verifies the age cap on the show, finds the episode by guid, attaches media sources in time and watched state. Season -> builds seasons, finds by number, adds anime season ids. Movie/series -> fetches meta, applies age cap, keeps the requested ID even if the meta resolves to another id (remembers art under the requested id), attaches sources for movies, sets ChildCount/RecursiveItemCount for series, applies watched state. Collection/boxset -> deep-listed box sets. View -> catalog view item. Unknown -> 404. A `marker` id recurses with source resolution forced. |
| `GET /Items/Root`, `GET /Users/{userId}/Items/Root` | Returns the root `UserRootFolder` item with a deterministic id. |
| `GET /Items/Counts` | All counts zero (media is not stored locally). |
| `GET /Items/Filters` | Returns `{Genres, Tags, OfficialRatings, Years, GenreItems}` for the parent view. Genres come from the catalog's genre extra options; other facets are computed from the first catalog page and cached 60 s per viewer scope. Box-set folders compute facets from their first 100 members. |
| `GET /Items/Filters2` | Same facets with `Genres` as `{Name, Id}` pairs, plus empty audio/subtitle language lists. |
| `GET /Genres` | Live channel groups when Live TV is active; otherwise the genre options of the parent view/box-set folder as genre items. |
| `GET /Genres/{name}` | Case-insensitive lookup across browsable catalogs. An unmatched name still returns a genre item (never 404) for stale links. |
| `GET /Studios`, `GET /Studios/{name}` | Studio facets from the parent view; named stub item. |
| `GET /Years`, `GET /Years/{year}` | Year facets as items; validates year 1850..current+10, 404 otherwise. |
| `GET /Persons` | Requires `SearchTerm`. Looks up the best matching person through metadata providers and returns one `Person` item (biography, birthday/death, birthplace, photo). |
| `GET /Persons/{name}` | Person lookup by name. Provider failure -> 503 (unlike search), unknown -> 404. Returns the person item. |
| `GET /Search/Hints` | Fast typeahead from LumiereDB only, limit 1..50 default 20, movie/series filtering. Empty when no Lumiere base is set or the profile has an age cap (hints carry no ratings). Returns `{SearchHints, TotalRecordCount}` with mapped hint rows. |
| `GET /Items/Latest`, `GET /Users/{userId}/Items/Latest` | Returns a bare array. Requires `ParentId`; empty if `jellyfinLatestRows === false`. For a collection parent, the box sets; for a catalog view, the first catalog page (limit 1..100 default 20, genre-required catalogs empty). Applies picks, type filter and watched state. |
| `GET /Items/{itemId}/Ancestors` | Only seasons and episodes. Season -> `[series]`; episode -> `[season, series]` when the season exists. Others -> `[]`. |
| `GET /Items/{itemId}/Similar`, `/Movies/{itemId}/Similar`, `/Shows/{itemId}/Similar` | Movies/series only. Looks up similar titles from metadata providers, builds cards, applies age cap and watched state, limit 1..40 default 12. |
| `GET /Items/{itemId}/Images` | Returns image info rows (`Primary`, `Backdrop`, `Logo`, `Thumb`) for remembered art, rebuilding from the descriptor when not held (fetch meta, build episode, deep-list collection). Unknown undecodable id -> 404; decodable item with no art -> `[]`. |
| `GET /Items/{itemId}/Images/{imageType}` and `.../{index}` | Anonymous. Supports `primary`, `backdrop`, `logo`, `thumb`; a tag prefix can request a wide primary variant. Missing image -> 404. Otherwise chooses the source URL, upgrades/sizes it from TMDB/TVDB/Fanart/Metahub renditions to the asked width/height, then either serves from the poster cache, reshapes posters to 2:3, relays bytes (with ETag and CSP), or 302-redirects to the image URL. Image delivery mode: `JELLYFIN_IMAGE_DELIVERY` = `auto` (relay only listed clients), `relay`, `redirect`; relay concurrency/timeout knobs exist. Live TV art always redirects directly. |
| `GET /Users/{userId}/Images/Primary`, `.../{index}`, `GET /UserImage?userId=` | Anonymous. 302 to the profile avatar URL from config; 404 when the profile or avatar is missing. Index ignored; `tag` ignored. |

## Continue Watching, Next Up, Upcoming, Calendar (`CLIENT`)

| Endpoint | Business logic |
| --- | --- |
| `GET /UserItems/Resume`, `GET /Users/{userId}/Items/Resume` | Media types must be video (otherwise empty). Reads `resumeSnapshot` (playstate table merged with tracker paused positions; a local play wins over a tracker copy of the same title). Drops dropped shows, applies anime-only config, filters `IncludeItemTypes`/`ExcludeItemTypes` (Series maps to Episode). Limit 1..100 default 20. Builds one meta per title (series index warmed), locates each episode, overlays resume position/percentage, deduplicates by item id, applies age cap and row art. |
| `GET /Shows/NextUp` | Shape flags `EnableResumable` (default true) and `EnableRewatching` (default false); optional `SeriesId`/`ParentId` scopes to one show. Candidates: local own-next-up rows first, tracker Next Up rows, anime sequel rows. Merges by show identity, filters dropped shows, on-hold shows (only for the shelf, not a show page), non-anime under anime-only config, and shows in Resume when `EnableResumable` is true. Without `EnableRewatching`, hides shows whose aired episodes are all watched unless a new episode aired. Skips unaired or undated episodes; picks the first unwatched episode from the current target onward using `Played` state, then applies the age cap and dedupes. Sorted by availability time, then tracker rank. Memoized with a deadline (`JELLYFIN_NEXTUP_DEADLINE_MS`, default 10 s). First episodes of an unplayed show start at S1E1. |
| `GET /Shows/Upcoming` | Episodes airing within `JELLYFIN_UPCOMING_DAYS` (default 90) plus a hold window (`JELLYFIN_UPCOMING_HOLD_HOURS`, 12 h) for just-aired ones. Shows: tracker-followed, watchlist shows (limit `JELLYFIN_UPCOMING_WATCHLIST_LIMIT`, 100), locally known shows (cap `JELLYFIN_UPCOMING_LOCAL_SHOWS`, 60), anime sequels. Mode `JELLYFIN_UPCOMING_MODE` (user setting `caught-up` or `airing`). Caught-up mode shows only next episodes for shows with all aired episodes watched and hides anything already in Next Up; airing mode shows the next episode for any followed show. Adds unreleased watchlist films (dates by release date or, with `jellyfinFilmDates = 'home'`, by first home release). Sorted by premiere date. Limits 1..100 default 20. |
| `GET /Shows/{seriesId}/Seasons` | Series only; returns seasons (with anime season ids and watched state). Empty if not found or above age cap. |
| `GET /Shows/{seriesId}/Episodes` | `Season` number or `SeasonId` selects a season (absent = all). `StartItemId` starts from that episode; `AdjacentTo` returns a window of the adjacent item (previous, current, next). Paged with `StartIndex`/`Limit`, default page = the whole selection. Watched state applied. |

## Playback: sources, streams, subtitles (`CLIENT`)

Sources come from the configured stream addon (`jellyfinStreamUrl`, profile override possible). Streams are cached briefly, coalesced and keyed per configuration, profile and client user agent. `JELLYFIN_MAX_MEDIA_SOURCES` (default 50) caps sources. Streams the client cannot play become read-only placeholder notices (unless `JELLYFIN_STREAM_NOTICES=false`). Each media source is mapped to a Jellyfin `MediaSourceInfo` with parsed release details (resolution, dynamic range, codecs, channels, languages, size, bitrate, duration). The default source receives the item's own ID so clients can select it by matching the item ID. Native/issued URLs are remembered so a playback redirect does not need a fresh search.

| Endpoint | Business logic |
| --- | --- |
| `GET/POST /Items/{itemId}/PlaybackInfo` | Live channel/programme -> live playback (`MediaSources`, `PlaySessionId`, `ErrorCode`). Movies/episodes only; age cap or wrong kind -> 404 with `ErrorCode: NotAllowed`. Outside profile viewing hours -> 200 with empty sources and `ErrorCode: NotAllowed`. Resolves sources from the addon (a named `MediaSourceId` keeps that version and skips group reordering; `Refresh: true` refreshes; `DeviceProfile`/capabilities passed as support). Default source gets the item id. Film version is remembered for intros. If no source is playable -> `ErrorCode: NoCompatibleStream`. `SkipSubtitles: true` omits addon subtitles on the first answer; a later call adds them after embedded tracks at the same indices. External subtitles are attached as `IsExternal: true` media streams pointing to `/Videos/{itemId}/{sourceId}/Subtitles/{index}/...`. Returns `{MediaSources, PlaySessionId}`. |
| `GET /Items/{itemId}/MediaSources` | Runs the same handler and returns only the `MediaSources` array. Used by clients that expect a direct list. |
| `GET /Videos/{itemId}/stream`, `stream.{ext}`, `stream/{filename}`, `/original`, `/original.{ext}`, `GET /Items/{itemId}/Download` | Live items go to the live stream redirect. Movies/episodes only, age-capped to 404. `/Download` checks `downloads !== false` for the profile (403). Outside viewing hours -> 403. If a named `MediaSourceId` was already issued a URL, it 302-redirects there without resolving again (preserves mid-playback URL). Else resolves, matches the wanted source (404 if gone), and 302-redirects to the chosen source path. |
| `GET /Videos/{itemId}/{mediaSourceId}/Subtitles/{index}/Stream.{format}` and `.../{index}/{start}/Stream.{format}` | Serves an external subtitle by index. Uses the offered track list remembered when the source's subtitles were built; if not held, re-resolves with full support and rebuilds the list. Unknown track -> 404. Converts SRT/WebVTT/ASS/JSON to the asked format; conversion failure -> 502. Cache: private 1 h when cacheable, otherwise no-store. Embedded tracks are sent as `IsExternal: false`; external indices follow them. |
| `POST /Items/{itemId}/ChooseFile` | Reads `Files` as `[{Name, Size}]`. Only for episodes: finds the file index matching season/episode (absolute numbering resolved through the series meta). Non-episode -> `{Index: null}`. Bad body/item -> 404. |
| `POST /Items/{itemId}/PlaybackInfo` on a theme song | Handled by the theme song module: returns a single audio media source. |
| Theme song audio routes (`/Audio/{id}/stream`, `/universal`, `/Items/{id}/Download`, `/Items/{id}/File`, `/Videos/{id}/stream`) | Resolves the anime theme song for the id; redirects to AnimeThemes, or streams it through the server when `JELLYFIN_THEME_SONGS_THROUGH_SERVER=true` (Range passthrough, no copy kept, 4 MB limit). |

### Subtitles detail

- External tracks = subtitle links carried by the stream + every configured addon declaring a subtitle resource, asked with the file hash, size and name. Anime titles with Kitsu/MAL ids are also asked by their IMDb id.
- Preferred languages from the profile's saved `SubtitleLanguages` list (or single preference) come first, up to `JELLYFIN_SUBTITLES_PER_PREFERRED_LANGUAGE` (10) per language. Others are spread round-robin with `JELLYFIN_SUBTITLES_PER_LANGUAGE` (3) each and total `JELLYFIN_SUBTITLES_MAX` (40). A stream's own subtitles stay ahead.
- Converted subtitle bodies are cached in memory (`JELLYFIN_SUBTITLE_BODY_CACHE_MB`).

## Skip markers, intros and theme songs (`CLIENT`)

| Endpoint | Business logic |
| --- | --- |
| `GET /MediaSegments/{itemId}` | Movies/episodes only (others -> empty list). Reads skip segments for the item with `includeSegmentTypes`/`IncludeSegmentTypes` filter. Sources per config skip-source choice (`auto`, `off`, or one/more of `publicmetadb`, `aniskip`, `introdb`); PublicMetaDB only when an API key exists. Each provider fills missing types (`Intro`, `Recap`, `Outro`), cached 7 days (`JELLYFIN_SEGMENTS_TTL`). AniSkip asks for the nearest release length within 10%; seasons/episodes are translated per provider (MAL, IMDb, TMDB numbering). Returns segments as `{Id, ItemId, Type, StartTicks, EndTicks}`. |
| `GET /AudioFingerprints/{itemId}` | Takes an episode id and `Kind` (`intro`/`credits`). Returns stored season fingerprint rows within 6 episodes of it as `{Episode, StartMs, Points}`. Invalid input -> 400. |
| `POST /AudioFingerprints/{itemId}` | Validates `Kind`, `StartMs` (0..24 h), base64 `Points` (multiple of 4, max 8000 points = 32000 bytes) and episode number 1..9999. Stores the fingerprint (table shared across users; one season accepts up to `JELLYFIN_FINGERPRINT_SEASON_MAX` 3000 episodes). Prunes rows older than `JELLYFIN_FINGERPRINT_DAYS` (365) at most hourly. Returns 204; bad input 400. |
| `GET /Items/{itemId}/Intros`, `GET /Users/{userId}/Items/{itemId}/Intros` | Disabled (`JELLYFIN_INTROS=false`) or no clips -> empty. Only playable films for the current profile. Picks configured intro clips matching the film version's visual tags/formats (versions resolved with a `JELLYFIN_INTROS_WAIT_MS`, 1.5 s, deadline). Version preference: `mediaSourceId` query, then the version last named in PlaybackInfo (cached in Redis), then default. `limit` caps the list, max `JELLYFIN_INTROS_MAX_CLIPS` 30. Returns `{Items, TotalRecordCount, StartIndex}`. |
| Intro clip routes (`GET /Items/{id}`, `PlaybackInfo`, `/Videos/{id}/stream`, `/original`, `Download`) | Resolve a configured intro clip by its encoded id and serve the clip item, playback info, or 302 to the clip URL. |
| `GET /Items/{itemId}/ThemeSongs`, `GET /Items/{itemId}/ThemeMedia` | Anime only (`jellyfinThemeSongs` = `animethemes`). Finds the MAL or AniList entry through the first episode / id aliases, queries AnimeThemes GraphQL (cached `JELLYFIN_THEME_SONGS_TTL`, 7 days), and picks the first opening, else first ending, cleanest cut (no overlap, NC preferred, no NSFW/spoiler, no dub group). Season = its own entry, show = first season. Empty when nothing matches. `ThemeMedia` wraps the songs with empty video/soundtrack results. |

## Playback reporting and watch state (`CLIENT`)

Reports are acknowledged with 204 first; the work runs after the response so playback is never blocked. Each event resolves the item's descriptor, metadata and runtime length (client's `Item.RunTimeTicks` > stream addon file duration > metadata runtime). Rows are written under every alias spelling of the title (IMDb, TMDB, TVDB, Kitsu/MAL for anime) so the same title opened from two catalogs shares one history.

Watched threshold: `JELLYFIN_PLAYED_THRESHOLD` (default 80%), or the profile's own `PlayedThresholdPercent` (50..100). If the profile has `creditsWatched` on and the file's outro marker fits the runtime (starts in the second half, ends near runtime end), passing the outro start counts as watched.

| Endpoint | Business logic |
| --- | --- |
| `POST /Sessions/Playing`, `POST /PlayingItems/{itemId}` | Live items are kept only as a watching session (see Live TV). Movies/episodes: resolves the session, collapses repeated starts of the same device/play session, and records `start` (writes table; reports start to trackers if watch tracking is on). Edge detection uses position and pause state so a resume comes through the pause edge. |
| `POST /Sessions/Playing/Progress`, `POST /PlayingItems/{itemId}/Progress` | Progress is not forwarded to trackers. Stores the latest position in the session cache (memory + Redis). A pause edge or resume edge triggers the corresponding state. On interval (`JELLYFIN_PROGRESS_WRITE_INTERVAL`, default 60 s) writes position to the table. If progress continuously plays past the watched mark (not a scrub jump), it counts finished and records a stop-watched once; if rewound below, position is written again but the watch stands. A pause at position 0 is not sent to trackers. |
| `POST /Sessions/Playing/Stopped`, `DELETE /PlayingItems/{itemId}` | Stop: evaluates watched (`reachedWatched`). A stop at/past the mark writes `played: true` and position 0; an earlier stop keeps the position (above the resume floor) for Continue Watching and clears the open session. Trackers get start/pause/stop edges, each with an event id keyed on position/edge time. A client that dies without a stop keeps the last tick, so a position-less stop can still decide. |
| `POST /Sessions/Playing/Ping` | Keepalive; touches the profile's live sessions at most once per `sessionTouchDue` window. Returns 204. |
| `POST /Users/{userId}/PlayedItems/{itemId}`, `POST /UserPlayedItems/{itemId}` | Marks played. `DatePlayed` query is parsed and clamped to now, recorded as the viewing date. For a season or series id, marks every aired episode (specials excluded for a whole series; a season marks that season's aired episodes). Writes all rows before replying so a read-back shows the full mark. Returns `UserItemData` (`Played: true`, `PlayCount: 1`, position 0, percentage 100, `LastPlayedDate`). Closes a still-open session for the item. Notifies trackers as one batch for a season/series, and undrops watched shows. Returns the state JSON. `stateGuard` handles live items. |
| `DELETE /Users/{userId}/PlayedItems/{itemId}`, `DELETE /UserPlayedItems/{itemId}` | Marks unplayed: writes `played: false`, position 0, no watched date; clears open session; tells trackers. Returns state JSON with `Played: false`. |
| `GET /UserItems/{itemId}/UserData`, `GET /Users/{userId}/Items/{itemId}/UserData` | Builds the item and returns its `UserData` (or 404). |
| `POST /UserItems/{itemId}/UserData`, `POST /Users/{userId}/Items/{itemId}/UserData` | One-call state edit. `Rating` -> rates the item (1..10 rounded, 0/null clears). `Played` boolean -> mark played/unplayed (with `LastPlayedDate`). `PlaybackPositionTicks` -> sets the resume position (below resume floor becomes 0, which removes it from Continue Watching). Writing position 0 also clears the resume point on connected trackers. Returns the new state (`Played`, position, percentage, `Rating`, `LastPlayedDate`). 400 if body has none of these. |
| `POST /UserItems/{itemId}/Rating`, `POST /Users/{userId}/Items/{itemId}/Rating` | Reads `likes` query (`true`/`false`; missing = clear). Drop logic: `false` on a series/season/episode drops the show (local table + tracker drop lists); `true` undrops. Rating saved in `jellyfin_ratings` and queued to trackers that accept ratings for that kind (Simkl movies/shows; MDBList all; PublicMetaDB movie/show/episode; AniList/MAL anime only). For clients with their own watchlist (Pelagica), a like also adds to watchlist and a clear/undrop removes it. Returns `{Key, ItemId, Likes}`; pushes user data over socket. |
| `DELETE /UserItems/{itemId}/Rating`, `DELETE /Users/{userId}/Items/{itemId}/Rating` | Same handler with `clear: true`: clears the rating, undrops the show, and for own-watchlist clients removes it from the watchlist. Returns `Likes: null`. |
| `POST /Users/{userId}/FavoriteItems/{itemId}`, `POST /UserFavoriteItems/{itemId}` | Live channel -> channel favourite (Live TV handler). Movies/series -> `setWatchlisted(true)`: writes to `jellyfin_watchlist`, removes other spellings, invalidates caches, queues watchlist writes to connected trackers (MDBList, Simkl, PublicMetaDB, AniList, MAL). Returns `IsFavorite: true` and pushes user data. |
| `DELETE /Users/{userId}/FavoriteItems/{itemId}`, `DELETE /UserFavoriteItems/{itemId}` | Same with `false`: removes from local watchlist (including other spellings) and queues removal to trackers. |

Additional playstate rules:

- A profile that does not write trackers still records rows in its own playstate table; only tracker calls are skipped.
- A finished watch adds a `kind: finish` watch row; a rewatch is detected with a gap based on runtime (or `JELLYFIN_REWATCH_MIN_GAP_MINUTES`).
- A mark of a title that is currently playing closes the open session first (sends the missing stop) and keeps the session until the client's own stop.
- Marks and plays send push notifications through the notifications service, and socket pushes update clients that listen.
- `PlayedUpTo` for an episode marks it and every aired earlier episode, specials left out; its tracker report is scoped as a series batch. The opposite `UnplayedFrom` exists in code for other clients.

## Playlists (`CLIENT`)

Stored per configuration and profile in the database. Limits: `JELLYFIN_PLAYLISTS_MAX` (200), `JELLYFIN_PLAYLIST_ITEMS_MAX` (1000). An entry's `PlaylistItemId` is its item's id, so a title appears once. Writes for an owner are serialized and use optimistic concurrency (`updatedAt`, 5 retries).

What can be added: movie (only a real Movie meta), episode, series (all aired episodes in season order; specials only when the whole show is added and it has regular seasons; absolute-numbered shows keep their episodes), season (aired episodes including specials of that season), box-set folder (members walked in folder order, series expanded to aired episodes, capped at the playlist limit). Unaired episodes are never added. Duplicate ids against what is already held are dropped.

| Endpoint | Business logic |
| --- | --- |
| `POST /Playlists` | Reads `Name` (required, max 200 chars) and `Ids` (array, repeated or comma list). Expands ids into playable titles, dedupes. Creates playlist if under the per-user cap; returns `{Id}`. 400 if no name or full. |
| `GET /Playlists/{playlistId}` | Returns `{OpenAccess: false, Shares: [], ItemIds}`. |
| `POST /Playlists/{playlistId}` | Rename (`Name`) and/or replace the whole list (`Ids`). 404 unknown, 204 on success. |
| `GET /Playlists/{playlistId}/Items` | Paged entries for the playlist (default all up to limit). Each entry has `PlaylistItemId`; entries that no longer build are dropped. |
| `POST /Playlists/{playlistId}/Items` | Adds `Ids` at optional `Position` (clamped). Adds only what is not already there; respects the item cap, reports `left` (titles not added for room) and `more` (reading stopped short). 404 unknown, 400 full, 204 success. |
| `DELETE /Playlists/{playlistId}/Items` | Removes entries named by `EntryIds`. 204, or 404 if none matched. |
| `POST /Playlists/{playlistId}/Items/{entryId}/Move/{newIndex}` | Moves one entry to the clamped index. 204, or 404. |
| `GET /Playlists/{playlistId}/Users` | `[]` (playlists are not shared). |
| `GET /Playlists/{playlistId}/Users/{userId}` | `{UserId, CanEdit: true}`. |
| `POST/DELETE /Playlists/{playlistId}/Users/{userId}` | 403 `Playlists are not shared here`. |
| `DELETE /Items/{itemId}`, `DELETE /Items` (`Ids`) | Deletes playlists only; other ids fall through. 204 if any removed, 404 if none, 401 if no config. |

A **Playlists** folder appears as an extra view once the user has at least one playlist; its item is a `ManualPlaylistsFolder` with a count and a cover taken from each playlist's first title (episode -> its show art). Playlists are also part of watch-history export/import (import adds missing titles to a same-name playlist, else creates it).

## SyncPlay (`CLIENT`)

Session groups live in a shared store (Redis when configured) and the engine handles time sync, buffering, ready/ignore-wait, queue and commands. A group is visible to the configuration that made it; with `JELLYFIN_SYNCPLAY_SCOPE=instance` every configuration sees every group (shows profile names across configs). Members are identified by `config + profile + deviceId`. Devices live in the socket service; a device that drops keeps its place for the grace period (`graceMs`). A back-end sweeper runs every second to expire offline members and advance groups.

| Endpoint | Business logic |
| --- | --- |
| `GET /SyncPlay/List` | Disabled -> `[]` (clients ask regardless). Else lists groups visible to this config as group info. |
| `GET /SyncPlay/{groupId}` | Group info; 404 if unknown or not visible. |
| `POST /SyncPlay/New` | Refused (403) for profiles with an age-rating cap. Needs a device id (400). Leaves any current group. Soft cap `maxGroups()` -> 503. If the device is currently playing, the new group starts from that item and position (playable items only). `GroupName` max 100 chars, default `{name}'s group`. Creates group and returns its info. |
| `POST /SyncPlay/Join` | Same age-cap refusal. Unknown group -> sends `GroupDoesNotExist` update to the device, 204. Leaves a previous group if switching. Adds the member via the engine and answers 204. |
| `POST /SyncPlay/Leave` | Removes this device; if not in a group sends `NotInGroup`. 204. |
| `POST /SyncPlay/{action}` | Handles `SetNewQueue`, `Queue`, `SetPlaylistItem`, `RemoveFromPlaylist`, `MovePlaylistItem`, `Pause`, `Unpause`, `Stop`, `Seek`, `Buffering`, `Ready`, `SetIgnoreWait`, `NextItem`, `PreviousItem`, `SetRepeatMode`, `SetShuffleMode`, `Ping`. Unknown action -> 404. Queue actions filter to playable items (movies/episodes), cap queue length and fix the start index; an empty playable queue sends `LibraryAccessDenied`. `Ping` only writes when the value moved. Engine results are pushed to members as `SyncPlayCommand` / `SyncPlayGroupUpdate` over sockets. Busy store lock -> 503. |

A user with an age-rating cap cannot create or join a group because the queue is shared. Group command events update playback in all member clients. On logout the member leaves the group.

## Live TV (`CLIENT`)

Live TV is available only when `JELLYFIN_LIVETV_ENABLED=true` and the configuration's playback addon declares live catalogs (a catalog is live when its type is `tv`, or it takes the `date` extra and the addon manifest sets `behaviorHints.epgProvider`). A profile with its own playback addon gets that addon's live catalog. Channels are read in addon order; each carries the addon's `channelNumber` or its position, logo and current programme. Channel lists are read up to `JELLYFIN_LIVETV_MAX_PAGES` (100) per catalog (AIOStreams lineups read to their end within memory `JELLYFIN_LIVETV_LINEUP_MB`), list reads wait up to `JELLYFIN_LIVETV_LIST_WAIT` (20 s), and on-now reads wait up to 4 s. A user held to an age rating gets no Live TV until channel groups are picked; viewing hours apply.

| Endpoint | Business logic |
| --- | --- |
| `GET /LiveTv/Info` | Live TV enabled -> service info (`AIOMetadata`, status Ok, enabled, enabled user = profile's Jellyfin user id). When not enabled this route falls to the stub (disabled info). |
| `GET /LiveTv/GuideInfo` | Guide range: now to 7 days ahead, back `behaviorHints.catchupDays` days (max 14). |
| `GET /LiveTv/Channels` | Channel page with filters: `StartIndex`, `Limit` (default unlimited, max 500; `Type=radio` -> empty), `IsFavorite`, `EnableFavoriteSorting` (favourites first), `AddCurrentProgram` (default true; looks up on-now programme). Group filter by `Genres` name or `GenreIds` genre item id; a profile's `Only these groups` narrows lists and guide. Favourites are stored per profile (shared across users that share history). Lists favourites only, non-favourites only, group pages, or all channels. Returns `{Items, TotalRecordCount, StartIndex}`. |
| `GET /LiveTv/Channels/{channelId}` | Single channel item with current programme; 404 when not placed in the lineup. |
| `GET /LiveTv/Programs`, `POST /LiveTv/Programs` | Programme page. Filters by `ChannelIds` (max 1000) or a group; if neither, first `JELLYFIN_LIVETV_GUIDE_CHANNELS` (100) guide channels. Time range from `MinStartDate`/`MaxStartDate`/`MinEndDate`/`MaxEndDate`, `HasAired`, `IsAiring`; default is next 24 hours. `LibrarySeriesId` filters by the series title; `SeriesTimerId` -> empty. Programme filters applied. |
| `GET /LiveTv/Programs/Recommended` | Same programme page but ignores sort parameters. |
| `GET /LiveTv/Programs/{programId}` | Single programme item (opened form). |
| Channel/programme items, playback and streaming | Through the normal item, PlaybackInfo and stream routes: live ids decode to `channel`/`program` descriptors. Playback builds live sources from the addon (same stream cache keyed per request without cache), pins the chosen URL for the session, and redirects. A `/Download` request for a live item returns 404 because the download path skips the live permission check. |
| Live favourites | `POST/DELETE /FavoriteItems/{channelId}` toggles the channel favourite for the profile. |
| Live watch reports | Start/progress/stop for live ids go to `recordLiveWatching`: keeps only an in-memory/Redis session position for the session list; writes nothing to history, Continue Watching, trackers, dashboard or year review. |

Nothing is recorded for live viewing. Recordings, timers, tuners, M3U and XMLTV are not offered (their routes are stubs or 404).

## Collections and other write endpoints (`CLIENT` — always return 403)

| Endpoint | Business logic |
| --- | --- |
| `POST /Collections`, `POST /Collections/{collectionId}/Items` | Always 403 `Collections are edited in the AIOMetadata configuration`. |
| `DELETE /Collections/{collectionId}/Items` | Same 403. |

Collections are configured in AIOMetadata and appear as box-set libraries and folder items (see `views.ts` and `collections.ts`).

## Sessions, remote control and client settings (`CLIENT`)

| Endpoint | Business logic |
| --- | --- |
| `GET /Sessions` | Lists connected devices from the socket service, across the profiles the caller controls (main user sees all profiles of the config; a profile-scoped caller only itself). Adds the caller's own session when not listed yet. Each session has user, server, client/device info, capabilities and now-playing item when present. Filters by `DeviceId` query. Returns a bare array. |
| `POST /Sessions/Capabilities`, `/Sessions/Capabilities/Full` | Reads from body or query: `PlayableMediaTypes`, `SupportedCommands`, `SupportsMediaControl`. Saves them per device (needs a device id). Returns 204 immediately; a failure is only logged. |
| `POST /Sessions/{sessionId}/Playing` | Sends a `Play` command to a controllable session: `ItemIds`, `PlayCommand` (default `PlayNow`), `ControllingUserId`, optional `StartPositionTicks`, `MediaSourceId`, `AudioStreamIndex`, `SubtitleStreamIndex`, `StartIndex`. 204 if delivered, 404 otherwise. |
| `POST /Sessions/{sessionId}/Playing/{command}` | Sends a `Playstate` command (`Pause`, `Unpause`, `Stop`, `NextTrack`, ...) with optional `SeekPositionTicks`. |
| `POST /Sessions/{sessionId}/Viewing` | Sends a `DisplayContent` general command with `ItemId`, `ItemName`, `ItemType`. |
| `POST /Sessions/{sessionId}/Command`, `.../{command}` | Sends a general command (`Name`, `Arguments`) or a named command with empty arguments. |
| `GET /DisplayPreferences/{id}` | Returns defaults (sort name ascending, image 250, horizontal, backdrop on, sidebar off) merged with stored prefs for this user + profile + `client` query. `Id` echoed. |
| `POST /DisplayPreferences/{id}` | Saves the body as preferences for that user/profile/client. 204. |
| `POST /Sessions/Viewing` | Stub: 204. |
| `POST /ClientLog/Document` | Stub: returns a fake log file name. |
| `GET /Playback/BitrateTest` | Stub: returns zero bytes of `Size` (clamped 1..10 MiB, default 100 KiB) as `application/octet-stream`. |

## Stub routes (`PROBE`)

These exist so stock clients probing them stay quiet. Unknown paths never get a 401 (some clients log out on it); after stubs a final handler returns 404 `Unsupported Jellyfin endpoint: METHOD /path`.

- Empty list (`{Items: [], TotalRecordCount: 0, StartIndex: 0}`): `/Artists`, `/Artists/AlbumArtists`, `/MusicGenres`, `/Channels`, `/Playlists` (unless playlist routes answered first), `/Items/{id}/Collections`, `/Trailers`, `/Items/Suggestions`, `/Users/{userId}/Suggestions`, `/Users/{userId}/Items/Intros`, `/Items/{id}/ThemeVideos`, `/Items/{id}/Chapters`, `/Videos/{id}/AdditionalParts`, `/System/ActivityLog/Entries`, `/LiveTv/Programs`, `/LiveTv/Recordings`, `/LiveTv/Timers`, `/LiveTv/SeriesTimers`, `/LiveTv/Channels`, `/LiveTv/Programs/Recommended`, `/LiveTv/Recordings/Folders`. Live TV routes run before stubs, so the real handlers win when Live TV is enabled.
- Empty arrays: `/Plugins`, `/ScheduledTasks`, `/Packages`, `/Repositories`, `/Notifications/Types`, `/Notifications/Services`, `/Auth/Keys`, `/Auth/PasswordResetProviders`, `/Auth/Providers`, `/Environment/Drives`, `/Library/PhysicalPaths`, `/Sessions/SyncPlay/List`, `/Items/{id}/SpecialFeatures`, `/Users/{userId}/Items/{id}/SpecialFeatures`, `/Items/{id}/LocalTrailers`, `/Users/{userId}/Items/{id}/LocalTrailers`, `/Movies/Recommendations`.
- `GET /LiveTv/Info` when Live TV is off: `{Services: [], IsEnabled: false, EnabledUsers: []}`.

## Pelagica call audit

Method: Static read of every `Paths.*` call and the JellyfinSDK 3.4.0 checkout. No request was sent to a server.

Follow-up implemented in the working tree: the watched-state refresh uses a one-item played probe (`Limit=1`, no images) to compare the total count and newest played date before paging history. Drift checks request only `userData` (no fields, no images). The resume sweep uses the app's 20-item progress limit, Home quick sync requests 11 rows and See All seeds them before requesting `StartIndex=11&Limit=37` when the full mirror walk is not ready, mirror sync pages request 48 rows to match the grid batch size and stay under AIOMetadata's default `JELLYFIN_LIST_PAGE_MAX` catalog cap, mirror image types dropped unused `.thumb`, and trickplay loads only when scrub preview uses server trickplay.

### Endpoint map

| Group | Operations | Call sites |
| --- | --- | --- |
| AIOMetadata route exists | 13 | 33 |
| Already AIOMetadata | 1 (`getItemMediaSources`) | 1 |
| AIOMetadata route needs a test | 1 (`getVideoStream`) | 2 |
| No AIOMetadata route, keep spec | 22 | see below |

### 1. Swap now: same handler, same response

The user ID moves from the query into the path. Response types stay the same.

| App call | Today | AIOMetadata path | Calls | Files |
| --- | --- | --- | --- | --- |
| `Paths.getItems` | `GET /Items` | `GET /Users/{userId}/Items` | 18 | 10 |
| `Paths.getItem` | `GET /Items/{itemId}` | `GET /Users/{userId}/Items/{itemId}` | 5 | 5 |
| `Paths.getResumeItems` | `GET /UserItems/Resume` | `GET /Users/{userId}/Items/Resume` | 3 | 3 |
| `Paths.getUserViews` | `GET /UserViews` | `GET /Users/{userId}/Views` | 2 | 2 |
| `Paths.getItemUserData` | `GET /UserItems/{itemId}/UserData` | `GET /Users/{userId}/Items/{itemId}/UserData` | 1 | 1 |
| `Paths.markFavoriteItem` | `POST /UserFavoriteItems/{itemId}` | `POST /Users/{userId}/FavoriteItems/{itemId}` | 1 | 1 |
| `Paths.unmarkFavoriteItem` | `DELETE /UserFavoriteItems/{itemId}` | `DELETE /Users/{userId}/FavoriteItems/{itemId}` | 1 | 1 |
| `Paths.markPlayedItem` | `POST /UserPlayedItems/{itemId}` | `POST /Users/{userId}/PlayedItems/{itemId}` | 1 | 1 |
| `Paths.markUnplayedItem` | `DELETE /UserPlayedItems/{itemId}` | `DELETE /Users/{userId}/PlayedItems/{itemId}` | 1 | 1 |

Total: 33 calls, 9 helpers, 1 new file.

Related cleanups:

- Remove the stock-Jellyfin fallback in `ItemDetailModel+Tracks.swift`. The app already uses `GET /Items/{itemId}/MediaSources`. The fallback only supports a server type that is no longer a target.
- Make `userID` a required argument for these helpers. Current callers already hold a user ID.

### 2. Swap after one server test

| App call | Today | AIOMetadata path | Calls | Test point |
| --- | --- | --- | --- | --- |
| `Paths.reportPlaybackStart` | `POST /Sessions/Playing` | `POST /PlayingItems/{itemId}` | 1 | Body shape for `PlaybackStateInfo` |
| `Paths.reportPlaybackProgress` | `POST /Sessions/Playing/Progress` | `POST /PlayingItems/{itemId}/Progress` | 1 | Body shape |
| `Paths.reportPlaybackStopped` | `POST /Sessions/Playing/Stopped` | `DELETE /PlayingItems/{itemId}` | 1 | DELETE with `PlaybackStopInfo` body. Keep the spec route if the server ignores the body |
| `Paths.getUserImage` | `GET /UserImage?userId=&tag=` | `GET /Users/{userId}/Images/Primary` | 2 | 302 redirect, `tag` ignored. Check avatar refresh and image caching |

### 3. Stream URL: test before swap

| App call | Today | Candidate | Calls | Risk |
| --- | --- | --- | --- | --- |
| `Paths.getVideoStream` | `GET /Videos/{itemId}/stream` | `GET /Videos/{itemId}/original` or `GET /Videos/{itemId}/stream/{filename}` | 2 | Current URL sends `container`, `isStatic`, `playSessionID` and `mediaSourceID`. The new route 302-redirects to a chosen source and may ignore the chosen version. Test multi-version titles first |

Call sites: `PlaybackSession+Resolution.swift` (direct play URL) and `PlaybackSession+Trickplay.swift` (scrub stills).

Keep the spec stream route if version selection breaks.

### 4. Keep the spec route: no AIOMetadata route

| Area | Operations | Calls |
| --- | --- | --- |
| Search | `getSearchHints` | 1 |
| Episodes, seasons, next up, similar | `getEpisodes`, `getSeasons`, `getNextUp`, `getSimilarItems` | 3, 1, 3, 1 |
| Playback info and segments | `getPostedPlaybackInfo`, `getItemSegments` | 3, 1 |
| Item images and trickplay | `getItemImage`, `getTrickplayTileImage` | 4, 1 |
| Subtitles | `searchRemoteSubtitles`, `downloadRemoteSubtitles`, `deleteSubtitle` | 2, 1, 1 |
| Settings | `getDisplayPreferences`, `updateDisplayPreferences` | 1, 1 |
| Identity | `getCurrentUser`, `getPublicSystemInfo` | 3, 1 |
| Quick Connect | `initiateQuickConnect`, `getQuickConnectState`, `authorizeQuickConnect` | 1, 1, 1 |
| Sign-in and sign-out | SDK `signIn(username:password:)`, `signIn(quickConnectSecret:)`, `signOut` | inside `JellyfinClient` |

Reasons:

- No AIOMetadata route exists.
- `GET /Items/{itemId}/MediaSources` returns only the source list. It cannot replace `POST /Items/{itemId}/PlaybackInfo`, which returns the play session ID and transcode URL.
- Web routes and addon admin routes do not fit an app client.

### 5. AIOMetadata-only features

These are new features, not replacements.

| Endpoint | Use for Pelagica |
| --- | --- |
| `POST /AIOStreams/PlayedUpTo/{itemId}` | Mark every episode up to an episode as played in one call. Good for a "watched up to here" action |
| `GET /AIOStreams/Users` + `POST /AIOStreams/Token` | Server profile list and sign-in with PIN check. Replaces local profile switching if PIN profiles are added |
| `GET /AIOStreams/History` | Paged server watch history |
| `POST /AIOStreams/History/Clear`, `GET /AIOStreams/History/Export` | Settings actions to clear or export history |
| `GET /AIOStreams/Activity` | Watch counts and sessions per user |
| `GET/POST /AudioFingerprints/{itemId}` | Stored intro and credits fingerprints. Useful only if the app adds local detection |
| `POST /Items/{itemId}/ChooseFile` | Server picks a local episode file from a list. The app has no local file list |

### Suggested order

| Step | Work | Calls | Risk |
| --- | --- | --- | --- |
| 1 | Add `Paths+AIOMetadata.swift`. Swap table 1. Drop the tracks fallback | 33 | Low |
| 2 | Swap playback reports and avatar route after a server test | 5 | Medium |
| 3 | Test `/Videos/{itemId}/original` or `stream/{filename}` for direct play | 2 | Medium |
| 4 | Add `PlayedUpTo`, then History/Activity, then PIN profiles | new | Feature work |

## Cross-cutting services and side effects

| Concern | Logic |
| --- | --- |
| Metadata and catalogs | `getCatalogs` builds the manifest catalog list for the profile tags (cached `JELLYFIN_VIEWS_TTL`, 300 s). `fetchMeta` and `fetchCatalogPage` read through the addon's normal metadata/catalog pipeline (all configured providers). `fetchWindow` walks a catalog with filters, offset and page size. |
| Trackers | Watched state, watchlist and dropped shows are read from the tracker chosen by profile `trackerSource`/`Continue Watching from` (`auto` merges paused from all, ticks/Next Up from first connected MDBList -> Simkl -> PublicMetaDB; `off`/server-only reads nothing). Writes are queued in the tracker outbox per account, retried with backoff; a profile that does not share history writes only its own accounts. |
| Watch state in responses | `applyWatchedState` merges tracker snapshot, local playstate rows, dropped set, ratings and watchlist into item `UserData`. Episode ticks derive from the show's watched counts; specials excluded from counts. |
| Watchlist state | `applyWatchlistState` matches entries by all provider ids and show identity, so the same title from two catalogs shows one heart. Dropped shows keep `Likes: false` over watchlist like. Local changes shadow tracker copies until the watchlist catalog cache window passes. |
| Caching | Stream cache (per config/profile/client), resume snapshot, watched snapshot (with fingerprint), Next Up/Upcoming memoized builds with deadlines, calendar cache (`JELLYFIN_CALENDAR_BLOCK_DAYS`, 120), facets 60 s, watchlist memo (`JELLYFIN_WATCHLIST_MEMO_TTL`, `JELLYFIN_WATCHLIST_HELD_TTL`), images/poster cache, subtitle bodies, fingerprints. |
| Notifications | Play start/pause/stop and marks notify the notifications service; watchlist and user-data changes push over sockets. |
| Errors | 404 with `{Message: ...}` for missing/unsupported items; 401 for auth; 403 for permission (age cap on SyncPlay, sharing playlists, downloads, viewing hours); 400 for invalid body; 502 for upstream subtitle/theme failures; 503 for provider/store unavailability. |

## Settings referenced by the Jellyfin server

| Setting | Default | Effect |
| --- | --- | --- |
| `JELLYFIN_API_ENABLED` | `false` | Enables the whole `/jellyfin/:userUUID` router. |
| `JELLYFIN_CUSTOM_CSS` | | CSS served via branding routes. |
| `JELLYFIN_TOKEN_TTL` | 2592000 s | Idle sign-in lifetime. |
| `JELLYFIN_TOKEN_TOUCH_INTERVAL` | 3600 s | How often last-used is written. |
| `JELLYFIN_QUICK_CONNECT_TTL` | 600 s | Quick Connect code lifetime. |
| `JELLYFIN_MAX_MEDIA_SOURCES` | 50 | Maximum media sources offered. |
| `JELLYFIN_RESOLVE_ON_OPEN` | `user` | Whether a title resolves streams on open (`always`/`never`/`user`). |
| `JELLYFIN_SUBTITLES_*` | 10/3/40 | Per-language and total subtitle caps. |
| `JELLYFIN_PLAYED_THRESHOLD` | 80 | Watched point percent. |
| `JELLYFIN_PROGRESS_WRITE_INTERVAL` | 60 s | Position write interval. |
| `JELLYFIN_LIST_PAGE_MAX` | 50 | Grid page cap on huge requests. |
| `JELLYFIN_NEXTUP_DEADLINE_MS` | 10000 | Next Up build deadline. |
| `JELLYFIN_UPCOMING_DAYS` / `_HOLD_HOURS` / `_MODE` | 90 / 12 / user | Upcoming shelf range and mode. |
| `JELLYFIN_CALENDAR_PAST_DAYS` / `_FUTURE_DAYS` | 75 / 365 | Date range clamp for calendar item queries. |
| `JELLYFIN_SYNCPLAY_SCOPE` | config | `instance` shares groups across configurations. |
| `JELLYFIN_LIVETV_*` | | Live TV enable, manifest/lineup memory, page and guide limits. |
| `JELLYFIN_IMAGE_DELIVERY` | `auto` | `auto` / `relay` / `redirect` for artwork. |
| `JELLYFIN_INTROS`, `JELLYFIN_THEME_SONGS_THROUGH_SERVER` | on / off | Intro clips and theme-song relay. |
| `JELLYFIN_FINGERPRINT_SEASON_MAX` / `_DAYS` | 3000 / 365 | Fingerprint storage limits. |

## Verification notes and gaps

- This is a static read of the source at `~/code/aiometadata`; no request was sent to a running AIOMetadata instance. No request was sent to AIOMetadata.
- Files read: `addon/lib/jellyfin/index.ts`, `context.ts`, `tokens.ts`, `quickConnect.ts`, `profiles.ts`, `views.ts`, `dto.ts`, `stubs.ts`, `playlists.ts`, `syncplay/routes.ts`, `livetv/routes.ts`, `themeSongs.ts`, `intros.ts`, `playstate.ts`, `watchlist.ts`, `dropped.ts`, `ratings.ts`, `segments.ts`, `fingerprints.ts`, `history.ts`, and the first part of `idsCodec.ts`. Not read in full: `items.ts`, `streams.ts`, `subtitles.ts`, `resume.ts`, `watched.ts`, the Live TV handler files, and the SyncPlay engine. Statements about those come from their call sites in `index.ts`.
- Exact response field lists for `UserDto`/`BaseItemDto` follow `dto.ts` and the item builder; some provider-specific fields were not enumerated here.
- Body shapes for the `PlayingItems` routes and the DELETE stop call need a test.
- Avatar redirect caching needs a test.
- Stream redirect behaviour with multiple versions needs a test.

## Keeping this list current

Recheck the route file against `jellyfin-openapi-stable.json` after route changes.
Use the normalization in this document: `:param` becomes `{}`, `{param}` becomes `{}`, paths ignore case, and trailing slashes are ignored. Compare both HTTP method and path. Treat `router.all` as covering the methods in the spec.
