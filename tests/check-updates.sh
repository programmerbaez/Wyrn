#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf -- "$WORK"' EXIT
ARCH="$(uname -m)"

cat > "$WORK/player.c" <<'SOURCE'
int main(void) { return 0; }
SOURCE
for fixture in good wrong-id unsigned; do
    app="$WORK/$fixture/Wyrm.app"
    mkdir -p "$app/Contents/MacOS"
    xcrun clang -target "${ARCH}-apple-macos12.0" "$WORK/player.c" -o "$app/Contents/MacOS/Wyrm"
    identifier="com.local.musicalocal"
    if [[ "$fixture" == wrong-id ]]; then identifier="com.example.other"; fi
    cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>$identifier</string>
  <key>CFBundleExecutable</key><string>Wyrm</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.1.0</string>
  <key>LSMinimumSystemVersion</key><string>12.0</string>
</dict></plist>
PLIST
    if [[ "$fixture" != unsigned ]]; then codesign --force --sign - "$app"; fi
    ditto -c -k --sequesterRsrc --keepParent "$app" "$WORK/$fixture.zip"
done
mkdir -p "$WORK/source"
printf 'parche, sin aplicación\n' > "$WORK/source/README.md"
ditto -c -k --keepParent "$WORK/source" "$WORK/source.zip"
mkdir -p "$WORK/unsafe/Wyrm.app/Contents"
ln -s "$WORK/source" "$WORK/unsafe/Wyrm.app/Contents/link"
(cd "$WORK/unsafe" && zip -qry "$WORK/unsafe.zip" Wyrm.app)
mkdir -p "$WORK/traversal/Wyrm.app/Contents"
printf 'contenido sintético\n' > "$WORK/traversal/Wyrm.app/Contents/placeholder-file"
(cd "$WORK/traversal" && zip -qr "$WORK/traversal.zip" Wyrm.app)
# Sustituye el nombre de la entrada por una ruta del mismo tamaño en ambas cabeceras ZIP.
LC_ALL=C perl -0777 -pi -e 's|Wyrm.app/Contents/placeholder-file|Wyrm.app/Contents/../../../outside|g' "$WORK/traversal.zip"
printf 'ZIP truncado\n' > "$WORK/corrupt.zip"
ditto "$WORK/good/Wyrm.app" "$WORK/installed.app"
ditto "$WORK/installed.app" "$WORK/backup.app"

swiftc -target "${ARCH}-apple-macos12.0" -module-cache-path "$WORK/modules" \
    -I "$ROOT/src/Services/UpdateArchive" \
    "$ROOT/src/Services/UpdateChecker.swift" "$ROOT/src/Services/UpdateInstaller.swift" \
    "$ROOT/src/Support/Formatting.swift" "$ROOT/tests/UpdateChecks.swift" -o "$WORK/check-updates"
"$WORK/check-updates" "$WORK" "$@"
