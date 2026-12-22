#!/bin/bash
# Builds dist/PatchLabel.app. Options: --install (copy to /Applications), --open (start it)
source "$(dirname "$0")/common.sh"
APP="${APP_OUT:-$ROOT/dist/PatchLabel.app}"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
build_core
[ -n "${SELFTEST:-}" ] && FLAGS+=(-D SELFTEST)
link PatchLabel "$APP/Contents/MacOS/PatchLabel"

if [ ! -f "$BUILD/AppIcon.icns" ] || [ "$ROOT/scripts/icon.swift" -nt "$BUILD/AppIcon.icns" ]; then
  swiftc -sdk "$SDK" -target "$TARGET" -o "$BUILD/icon" "$ROOT/scripts/icon.swift"
  rm -rf "$BUILD/AppIcon.iconset"
  "$BUILD/icon" "$BUILD/AppIcon.iconset"
  iconutil -c icns "$BUILD/AppIcon.iconset" -o "$BUILD/AppIcon.icns"
fi
cp "$BUILD/AppIcon.icns" "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>PatchLabel</string>
  <key>CFBundleDisplayName</key><string>PatchLabel</string>
  <key>CFBundleIdentifier</key><string>se.patchlabel.app</string>
  <key>CFBundleExecutable</key><string>PatchLabel</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>CFBundleDocumentTypes</key><array><dict>
    <key>CFBundleTypeName</key><string>PatchLabel Project</string>
    <key>CFBundleTypeRole</key><string>Editor</string>
    <key>LSHandlerRank</key><string>Owner</string>
    <key>LSItemContentTypes</key><array><string>se.patchlabel.project</string></array>
    <key>NSDocumentClass</key><string>LabelDocument</string>
    <key>CFBundleTypeIconFile</key><string>AppIcon</string>
  </dict></array>
  <key>UTExportedTypeDeclarations</key><array><dict>
    <key>UTTypeIdentifier</key><string>se.patchlabel.project</string>
    <key>UTTypeDescription</key><string>PatchLabel Project</string>
    <key>UTTypeConformsTo</key><array><string>public.data</string><string>public.content</string></array>
    <key>UTTypeTagSpecification</key><dict>
      <key>public.filename-extension</key><array><string>patchlabel</string></array>
    </dict>
  </dict></array>
</dict></plist>
P
codesign --force --sign - "$APP" >/dev/null 2>&1
echo "Built $APP"
for a in "$@"; do case "$a" in
  --install) rm -rf /Applications/PatchLabel.app; cp -R "$APP" /Applications/; APP=/Applications/PatchLabel.app; echo "Installed $APP";;
  --open) open "$APP";;
esac; done
