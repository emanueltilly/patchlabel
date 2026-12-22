#!/bin/bash
# Builds a separate test copy of the app, drives it with real events and writes screenshots.
# Usage: ui-test.sh <output-folder>
set -euo pipefail
OUT="$(cd "${1:?output folder}" && pwd)"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export SELFTEST=1 APP_OUT="$ROOT/.build/PatchLabelTest.app"
"$ROOT/scripts/build-app.sh"
plutil -replace CFBundleIdentifier -string se.patchlabel.uitest "$APP_OUT/Contents/Info.plist"
codesign --force --sign - "$APP_OUT" 2>/dev/null
mkdir -p "$OUT/library"
PATCHLABEL_OUT="$OUT" PATCHLABEL_LIBRARY="$OUT/library" "$APP_OUT/Contents/MacOS/PatchLabel" -ApplePersistenceIgnoreState YES -NSQuitAlwaysKeepsWindows NO
