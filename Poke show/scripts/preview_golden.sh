#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
POKE_SPECIES="${1:-gyarados}"
case "$POKE_SPECIES" in
  gyarados|magikarp) ;;
  *) print -u2 'Choose gyarados or magikarp.'; exit 1 ;;
esac
if pgrep -f "$HOME/Applications/PokeShow.app/Contents/MacOS/PokeShow" >/dev/null; then
  print -u2 'Quit Poke Show from its wave menu before opening an isolated golden preview.'
  exit 1
fi
mkdir -p test-output
dist/PokeShow.app/Contents/MacOS/PokeShow --seed 42 --preview-golden \
  --preview-species "$POKE_SPECIES" --preview-time 1.1 --preview-hold \
  --render-preview "$PWD/test-output/golden-${POKE_SPECIES}.png"
