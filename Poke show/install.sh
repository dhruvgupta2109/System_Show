#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")"
zsh make_app.sh "${1:-1.4.0}"
mkdir -p "$HOME/Applications"
if pgrep -f "$HOME/Applications/PokeShow.app/Contents/MacOS/PokeShow" >/dev/null; then
  print -u2 "Quit Poke Show from its wave menu, then run install.sh again."
  exit 1
fi
rm -rf "$HOME/Applications/PokeShow.app"
ditto dist/PokeShow.app "$HOME/Applications/PokeShow.app"
codesign --verify --deep --strict "$HOME/Applications/PokeShow.app"
print "Installed: $HOME/Applications/PokeShow.app"
print 'Start with: open "$HOME/Applications/PokeShow.app"'
