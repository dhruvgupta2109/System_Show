#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
POKE_SPECIES="${1:-gyarados}"
case "$POKE_SPECIES" in
  gyarados|lapras|mantine|magikarp|finizen) ;;
  *) print -u2 'Choose gyarados, lapras, mantine, magikarp, or finizen.'; exit 1 ;;
esac
mkdir -p test-output/animation
for POKE_TIME in 0.8 1.5 2.2 3.0 3.8 4.8; do
  dist/PokeShow.app/Contents/MacOS/PokeShow --seed 42 \
    --preview-species "$POKE_SPECIES" --preview-time "$POKE_TIME" \
    --render-preview "$PWD/test-output/animation/${POKE_SPECIES}-${POKE_TIME}.png"
done
print "Frames saved in $PWD/test-output/animation"
