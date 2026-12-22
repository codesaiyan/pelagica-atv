# swift-tagged decision

Date: 2026-12-22
Package: `pointfreeco/swift-tagged`

## Decision

Reject. Do not add `swift-tagged`.

## Reasons

- The app has no `Tagged` types today. Jellyfin item, user, profile, library and
  source IDs already have clear names and narrow scope.
- `JellyfinAPI` models expose raw `String?` IDs. GRDB rows, `UserDefaults` keys
  and navigation routes also use raw strings. Every boundary would need
  conversion wrappers.
- Tagging would not remove a known bug class in this codebase. Most ID mixing
  risks are already limited by function names and small call sites.
- The migration would touch models, mirror rows, tests and SwiftUI navigation,
  with a new dependency and build cost for little gain.
- `TaggedTime` does not fit the mixed tick, second and `TimeInterval` helpers.
  Those helpers already make units explicit.

## Revisit when

- An ID mix-up bug reaches users, or two ID domains share a type and cross
  call sites often. Then prototype one domain first (for example item ID).
