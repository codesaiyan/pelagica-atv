#!/usr/bin/env bash
#
# Build the unsigned Apple TV IPA.
#
# Usage:
#   scripts/build-unsigned-ipa.sh [--output PATH]
#
set -euo pipefail
cd "$(dirname "$0")/.."
export GIT_CONFIG_PARAMETERS="'safe.bareRepository=all'"
exec python3 scripts/build_unsigned_ipa.py "$@"
