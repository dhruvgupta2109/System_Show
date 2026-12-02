#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")"
POKE_DEV="$(xcode-select -p)"
POKE_TEST_FLAGS=()
if [[ -d "$POKE_DEV/Library/Developer/Frameworks/Testing.framework" ]]; then
  POKE_FRAMEWORKS="$POKE_DEV/Library/Developer/Frameworks"
  POKE_TEST_FLAGS=(-Xswiftc -F -Xswiftc "$POKE_FRAMEWORKS" -Xlinker -F -Xlinker "$POKE_FRAMEWORKS" -Xlinker -rpath -Xlinker "$POKE_FRAMEWORKS")
fi
swift test --disable-xctest --enable-swift-testing "${POKE_TEST_FLAGS[@]}"
zsh make_app.sh
mkdir -p test-output
dist/PokeShow.app/Contents/MacOS/PokeShow --seed 42 --smoke-test 16 --report "$PWD/test-output/smoke.json"
dist/PokeShow.app/Contents/MacOS/PokeShow --seed 42 --interaction-test 16 --report "$PWD/test-output/interaction.json"
dist/PokeShow.app/Contents/MacOS/PokeShow --seed 42 --golden-test --interaction-test 16 --report "$PWD/test-output/golden-interaction.json"
dist/PokeShow.app/Contents/MacOS/PokeShow --seed 42 --golden-test --release-all-test --interaction-test 16 --report "$PWD/test-output/release-all.json"
print "Core, desktop, ball, statistics and Release All checks passed. Reports: $PWD/test-output"
