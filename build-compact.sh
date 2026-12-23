#!/usr/bin/env bash
# Wyrm — empaqueta la app YA compilada para publicarla: ZIP + SHA-256. No compila.
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
APP="$ROOT/release/app/Wyrm.app"
ZIP_DIR="$ROOT/release/zip"

fail() { echo "[ERROR] $1" >&2; exit 1; }

[[ "$(uname -s)" == Darwin ]] || fail 'Se requiere macOS.'
[[ -d "$APP" ]] || fail "No existe $APP. Ejecuta primero ./build.sh"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
EXPECTED="$(sed -n 's/^RELEASE_VERSION="\(.*\)"$/\1/p' "$ROOT/build.sh")"
[[ "$VERSION" == "$EXPECTED" ]] || fail "La app es $VERSION y build.sh indica $EXPECTED. Ejecuta ./build.sh"

# Evita publicar una app anterior a los últimos cambios del código o sus recursos.
NEWER="$(find "$ROOT/MusicaLocal.swift" "$ROOT/src" "$ROOT/resources" "$ROOT/assets" "$ROOT/build.sh" \
    "$ROOT/LICENSE.md" "$ROOT/TERMINOS_Y_CONDICIONES.md" "$ROOT/PRIVACIDAD.md" \
    -type f ! -name .DS_Store -newer "$APP/Contents/MacOS/Wyrm")"
[[ -z "$NEWER" ]] || fail "Hay cambios posteriores a la compilación. Ejecuta ./build.sh y prueba la app:
$NEWER"

codesign --verify --deep --strict "$APP" || fail 'La firma de la app no es válida.'

mkdir -p "$ZIP_DIR"
TMP="$(mktemp -d "$ROOT/release/.build.XXXXXXXX")"
trap 'rm -rf -- "$TMP"' EXIT

NAME="Wyrm V$VERSION.zip"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$TMP/$NAME"

# Se comprueba el ZIP extrayéndolo, igual que hará quien lo descargue.
ditto -x -k "$TMP/$NAME" "$TMP/check"
codesign --verify --deep --strict "$TMP/check/Wyrm.app" || fail 'La app extraída del ZIP no supera la verificación.'

(cd "$TMP" && shasum -a 256 "$NAME" > "$NAME.sha256" && shasum -a 256 -c "$NAME.sha256" >/dev/null)
mv -f "$TMP/$NAME" "$TMP/$NAME.sha256" "$ZIP_DIR/"

echo "ZIP:     $ZIP_DIR/$NAME"
echo "SHA-256: $(cut -d ' ' -f 1 "$ZIP_DIR/$NAME.sha256")"
