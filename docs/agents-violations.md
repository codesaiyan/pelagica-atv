# Agent rule exceptions

- `Pelagica/TV/UI/Player/ScrubPreviewViewHost.swift`: wraps AetherEngine's `AetherScrubPreviewView` with `UIViewRepresentable` so the engine's compositor can draw scrub previews for Dolby Vision Profile 5 and AV1 Profile 10.0. The engine exposes no SwiftUI wrapper for this view.
