#!/usr/bin/env bash
# Regenerates Pelagica.xcodeproj from project.yml.
# The project is not committed. Run this after cloning and after changing project.yml.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

command -v xcodegen >/dev/null || {
  echo "xcodegen is missing. Install it with: brew install xcodegen" >&2
  exit 1
}

# Monotonic build number so a sideloaded build replaces the previous one.
PELAGICA_BUILD_VERSION="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
export PELAGICA_BUILD_VERSION

xcodegen generate --spec project.yml

# Keep the resolved versions inside the generated workspace, like Xcode writes them.
RESOLVED="Pelagica.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
mkdir -p "$(dirname "$RESOLVED")"
cp Package.resolved "$RESOLVED"

echo "Generated Pelagica.xcodeproj (build $PELAGICA_BUILD_VERSION)."
