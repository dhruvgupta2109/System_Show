#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(uname -s)" != Darwin ]]; then
  print -u2 "Poke Show currently requires macOS 13 or later."
  exit 1
fi
if ! xcrun --find swift >/dev/null 2>&1; then
  print -u2 "Install Apple's build tools with: xcode-select --install"
  exit 1
fi
swift build -c release
POKE_BIN="$(swift build -c release --show-bin-path)"
if [[ "${1:-}" == --build-only ]]; then
  print "Built: $POKE_BIN/PokeShow"
  exit 0
fi
exec "$POKE_BIN/PokeShow" "$@"
