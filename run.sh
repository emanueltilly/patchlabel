#!/bin/bash
# Starts PatchLabel without installing it. Rebuilds first if the source has changed.
# Usage: ./run.sh [project.patchlabel]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
APP="$ROOT/dist/PatchLabel.app"
STAMP="$APP/Contents/Info.plist"   # written last by the build

if [ ! -f "$STAMP" ] || [ -n "$(find "$ROOT/Sources/LabelCore" "$ROOT/Sources/PatchLabel" "$ROOT/scripts" -type f -newer "$STAMP" | head -1)" ]; then
  if pgrep -f "$APP/Contents/MacOS/PatchLabel" >/dev/null; then
    echo "The source has changed. Quit PatchLabel (Cmd-Q), then run this again." >&2; exit 1
  fi
  echo "Building PatchLabel..."
  "$ROOT/scripts/build-app.sh"
fi
if [ $# -gt 0 ]; then open -a "$APP" "$@"; else open "$APP"; fi
