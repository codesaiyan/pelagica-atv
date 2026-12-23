# Jellyfin Endpoints Outside the OpenAPI Spec

Date: 2026-12-23
Spec: `jellyfin-openapi-stable.json` (Jellyfin API 12.4.0)
Scope: Routes in the Jellyfin-compatible router that are not in the spec.

Paths are relative to `/jellyfin/{userUUID}` unless noted under Addon Admin.
The source uses `:param`; paths below use `{param}` to match the spec.
The router has 38 method and path entries outside the spec, plus 5 addon admin routes.

These routes fall into four groups:

- Compatibility aliases for user-scoped client calls.
- Jellyfin-shaped routes for media, images and episode helpers.
- Extension routes for account, activity, history and playback helpers.
- Web landing and redirect routes.

They are not part of the OpenAPI contract. Keep them stable for existing clients, but do not use them for new Jellyfin API work.

Auth note: the web routes and user avatar image routes are public. Most other Jellyfin router routes require auth. The addon admin routes require a config session or the config password.

## Compatibility Aliases

These routes share a handler with a canonical endpoint that is in the spec.

| Endpoint | What it does | How it can be used |
| --- | --- | --- |
| `GET /Users/{userId}/Views` | Same handler as `GET /UserViews`. Returns library views plus Live TV and playlist folders when enabled. | Clients that put the user ID in the library path. |
| `GET /Users/{userId}/GroupingOptions` | Same handler as `GET /UserViews/GroupingOptions`. Returns each view as `{Name, Id}`. | Clients that ask for grouping options with a user-scoped path. |
| `POST /Users/{userId}/Configuration` | Same handler as `POST /Users/Configuration`. Saves the user configuration JSON and returns 204. | Clients that send user preferences with the user ID in the path. |
| `GET /Users/{userId}/Items` | Same handler as `GET /Items`. Returns a paged item list with filters, search, sort and paging. | Clients that use the user-scoped item list route. |
| `GET /Users/{userId}/Items/Latest` | Same handler as `GET /Items/Latest`. Returns a bare array of recent items for a parent ID. | Clients that build Home rows from this path. |
| `GET /Users/{userId}/Items/Resume` | Same handler as `GET /UserItems/Resume`. Returns resumable movies and episodes. | Clients that use the user-scoped Continue Watching path. |
| `GET /Users/{userId}/Items/Root` | Same handler as `GET /Items/Root`. Returns the root library folder item. | Clients that browse from a user-scoped root. |
| `GET /Users/{userId}/Items/{itemId}` | Same handler as `GET /Items/{itemId}`. Returns one item, with details for the page. | Clients that build item detail URLs with a user prefix. |
| `GET /Users/{userId}/Items/{itemId}/UserData` | Same handler as `GET /UserItems/{itemId}/UserData`. Returns played state, playback position, favorite state and rating. | Clients that read watch state using the user-scoped path. |
| `POST /Users/{userId}/Items/{itemId}/UserData` | Same handler as `POST /UserItems/{itemId}/UserData`. Records played state, playback position and rating, then returns the new state. | Players that save watch progress with a user-scoped path. |
| `POST /Users/{userId}/Items/{itemId}/Rating` | Same handler as `POST /UserItems/{itemId}/Rating`. Sets a like or dislike from `Likes` and can change watchlist state. | Clients that rate using the user-scoped path. |
| `DELETE /Users/{userId}/Items/{itemId}/Rating` | Same handler as `DELETE /UserItems/{itemId}/Rating`. Clears the rating and undrops the title. | Clients that clear a rating using the user-scoped path. |
| `POST /Users/{userId}/PlayedItems/{itemId}` | Same handler as `POST /UserPlayedItems/{itemId}`. Marks an item played, records history and returns user data. | Clients that call this user-scoped played path. |
| `DELETE /Users/{userId}/PlayedItems/{itemId}` | Same handler as `DELETE /UserPlayedItems/{itemId}`. Marks an item unplayed and returns user data. | Clients that call this user-scoped played path. |
| `POST /Users/{userId}/FavoriteItems/{itemId}` | Same handler as `POST /UserFavoriteItems/{itemId}`. Adds the item to the watchlist or favorites and returns user data. | Clients that write favorites under the user path. |
| `DELETE /Users/{userId}/FavoriteItems/{itemId}` | Same handler as `DELETE /UserFavoriteItems/{itemId}`. Removes the item from the watchlist or favorites. | Clients that remove favorites under the user path. |
| `POST /PlayingItems/{itemId}` | Same as `POST /Sessions/Playing`. Reports that playback started. | Clients that call this playback report path. |
| `POST /PlayingItems/{itemId}/Progress` | Same as `POST /Sessions/Playing/Progress`. Reports playback progress. | Clients that send progress to this path. |
| `DELETE /PlayingItems/{itemId}` | Reports that playback stopped. It uses the same stop path as `POST /Sessions/Playing/Stopped`. | Clients that send stop with `DELETE` instead of `POST`. |

## Jellyfin-Shaped Routes Not in the Spec

| Endpoint | What it does | How it can be used |
| --- | --- | --- |
| `GET /Users/{userId}/Images/Primary` | Public. Redirects 302 to the profile avatar URL. Returns 404 when the user or avatar is missing. | Clients that load user avatars from the user image path. |
| `GET /Users/{userId}/Images/Primary/{index}` | Same as above. The index is ignored. | Clients that append an image index to the avatar URL. |
| `POST /Items/{itemId}/ChooseFile` | Reads `Files` as an array of `{Name, Size}`. For an episode, returns `{Index}` for the file that matches the season and episode. Other item types return `{Index: null}`. Returns 404 with no files or item. | Clients that ask the server to pick the right local file from a list of versions. |
| `GET /Items/{itemId}/MediaSources` | Runs the playback info handler and returns only the `MediaSources` array. | Clients that expect a direct media source list. Clients that need full playback info should use `/Items/{itemId}/PlaybackInfo`. |
| `GET /Videos/{itemId}/stream/{filename}` | Resolves a playable source and redirects 302 to it. The filename is ignored. Live streams use the live stream path. | Clients that build a stream URL with a filename suffix. |
| `GET /Videos/{itemId}/original` | Redirects 302 to the chosen playable source, with the same checks as the video stream route. | Clients that request the original file for a movie or episode. |
| `GET /Videos/{itemId}/original.{ext}` | Same as above, with a file extension in the path. | Clients that add a container extension to the original file URL. |
| `GET /AudioFingerprints/{itemId}` | Takes an episode ID and a `Kind` query for intro or credits. Returns `{Items}` with stored season fingerprints, or 400 when the input is invalid. | Clients that skip intros and credits from stored audio fingerprints. |
| `POST /AudioFingerprints/{itemId}` | Saves a season fingerprint from the request body. Needs an episode, a kind, `StartMs` and `Points`. Returns 204, or 400 on invalid input. | Clients that upload detected audio fingerprints so other episodes can reuse them. |

## Extension Routes

These routes are under the authenticated Jellyfin router, but they are not part of the Jellyfin API.

| Endpoint | What it does | How it can be used |
| --- | --- | --- |
| `GET /AIOStreams/Users` | Lists configured profiles as `{user, avatar, hidden, needs}`. `needs` is `pin` when the profile needs a PIN to switch. | Account pickers on a local dashboard or companion client. |
| `POST /AIOStreams/Token` | Reads `UserId` and optional `Pw`. Checks the profile PIN, signs in that profile, and returns a session token response. | Profile switch and sign-in flows that need PIN checks. |
| `GET /AIOStreams/Activity` | Returns `{users, sessions}`. Users carry history counts (`played`, `movies`, `episodes`, `inProgress`, `favorites`, `lastAt`), lock state and a history ID. Sessions appear only for an unrestricted caller. | Dashboard activity and watch-count views. |
| `GET /AIOStreams/History` | Returns paged watch history as `{items, cursor}`. Supports `userId`, `limit` (1 to 200, default 50), `cursor` and `source=local`. Returns 404 for an unknown user. | History pages, incremental history sync and local-only views. |
| `POST /AIOStreams/History/Clear` | Reads `userId` and optional `itemKeys` (up to 1,000). Clears all history for that user or only the named items. Returns `{cleared}`. | Dashboard "clear history" and remove-selected actions. It is local only, so a tracker can add rows back on its next sync. |
| `GET /AIOStreams/History/Export` | Streams a JSON attachment named `watch-history-{userUUID}.json`. Holds export time, user metadata and history `rows`. | Backup or export of watch history for owned profiles. |
| `POST /AIOStreams/PlayedUpTo/{itemId}` | Accepts an episode ID and records that every episode up to it is played. Returns 204, or 404 when the item is not an episode. | Bulk mark-watched actions from a client or dashboard. |

## Web Routes

These routes are public and help clients find a valid `web` path during setup.

| Endpoint | What it does | How it can be used |
| --- | --- | --- |
| `ALL /` | Redirects 302 to `{baseUrl}/web/`. | Clients that cut the API base at `/web` and probe the root. |
| `ALL /web` | Sends an HTML landing page. It explains that this address is a Jellyfin-compatible API, not a web client, and shows the server URL. | Browser visits and clients that probe `/web` during setup. |
| `ALL /web/index.html` | Same HTML landing page as `/web`. | Clients that probe the explicit index path. |

## Addon Admin Routes

These routes are mounted on the addon at `/api/jellyfin/{userUUID}/...`, not under the Jellyfin router. They share the Jellyfin API enabled gate and use the login rate limit. A request needs a config session or the config `password` in the body.

| Endpoint | What it does | How it can be used |
| --- | --- | --- |
| `POST /api/jellyfin/{userUUID}/quick-connect/approve` | Reads `code` and optional `profile`. Approves a pending Quick Connect device for that profile. Returns `{approved, device, app, profile}`, or 404 when the code expired or is unknown. | Configuration page or dashboard approval of a Quick Connect sign-in. |
| `POST /api/jellyfin/{userUUID}/played-thresholds` | Returns `{serverDefault, profiles}` where each profile has its watched percentage. | Read watched-threshold settings for all profiles. |
| `POST /api/jellyfin/{userUUID}/played-threshold` | Reads optional `profile` and `percent` (50 to 100, or null to clear). Saves the per-profile watched threshold. Returns `{profile, percent}`. | Change the watched percentage for one profile. |
| `POST /api/jellyfin/{userUUID}/forget-imported` | Reads optional `profile`. Removes imported playstate history for that profile. Returns `{removed}`. | Reset imported watch history before a fresh import. |
| `POST /api/jellyfin/{userUUID}/import-watchlist` | Reads optional `profile` and `services`. Imports a watchlist from connected services. Returns the import result, 400 with no valid service, or 409 when a service is not connected. | Pull an external watchlist into the server watchlist. |

## Keeping This List Current

Recheck the route file against `jellyfin-openapi-stable.json` after route changes.
Use the normalization in this document: `:param` becomes `{}`, `{param}` becomes `{}`, paths ignore case, and trailing slashes are ignored. Compare both HTTP method and path. Treat `router.all` as covering the methods in the spec.
