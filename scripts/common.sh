# Shared by the build scripts. Calls swiftc directly, so only Apple's Command Line Tools are needed.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD="$ROOT/.build"
TARGET="$(uname -m)-apple-macosx14.0"
mkdir -p "$BUILD"

# Newest SDK the installed compiler accepts (the default one can be too new for it).
pick_sdk() {
  local probe="$BUILD/probe.swift" sdk
  echo 'import SwiftUI' > "$probe"
  for sdk in "${SDKROOT:-}" "$(xcrun --show-sdk-path 2>/dev/null || true)" \
             $(ls -d /Library/Developer/CommandLineTools/SDKs/MacOSX[0-9]*.sdk 2>/dev/null | sort -rV); do
    [ -d "$sdk" ] || continue
    if swiftc -typecheck -sdk "$sdk" -target "$TARGET" "$probe" >/dev/null 2>&1; then echo "$sdk"; return; fi
  done
  echo "No usable macOS SDK found. Run: xcode-select --install" >&2; exit 1
}
SDK="$(pick_sdk)"
FLAGS=(-sdk "$SDK" -target "$TARGET" -swift-version 5 -O)

build_core() {
  (cd "$BUILD" && swiftc "${FLAGS[@]}" -wmo -parse-as-library -emit-library -static -emit-module \
    -module-name LabelCore -o "$BUILD/libLabelCore.a" "$ROOT"/Sources/LabelCore/*.swift)
}
# link <module> <output>
link() {
  swiftc "${FLAGS[@]}" -wmo -module-name "$1" -I "$BUILD" -L "$BUILD" -lLabelCore -o "$2" "$ROOT/Sources/$1"/*.swift
}
