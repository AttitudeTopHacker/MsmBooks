#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

PKG_NAME="msmbooks"
PUBSPEC_VERSION="$(sed -n 's/^version:[[:space:]]*\([0-9.]*\).*/\1/p' "$ROOT_DIR/pubspec.yaml" | head -n1)"
PKG_VERSION="${PKG_VERSION:-${PUBSPEC_VERSION:-1.0.10}}"
ARCH="$(dpkg --print-architecture)"
BUNDLE_DIR="$ROOT_DIR/build/linux/x64/release/bundle"
STAGE_DIR="$ROOT_DIR/build/linux/x64/release/deb_pkg"
DEB_OUT="$ROOT_DIR/build/linux/x64/release/${PKG_NAME}_${PKG_VERSION}_${ARCH}.deb"
SVG_ICON="$ROOT_DIR/assets/icon/msmbooks.svg"

if [[ ! -x "$BUNDLE_DIR/msm_books" ]]; then
  echo "Release bundle not found; building Linux Desktop bundle first..."
  "$ROOT_DIR/scripts/build_desktop_linux.sh"
fi

rm -rf "$STAGE_DIR"
mkdir -p \
  "$STAGE_DIR/DEBIAN" \
  "$STAGE_DIR/opt/$PKG_NAME" \
  "$STAGE_DIR/usr/bin" \
  "$STAGE_DIR/usr/share/applications" \
  "$STAGE_DIR/usr/share/pixmaps"

# Copy compiled Flutter Linux bundle
cp -a "$BUNDLE_DIR/." "$STAGE_DIR/opt/$PKG_NAME/"
chmod 0755 "$STAGE_DIR/opt/$PKG_NAME/msm_books"

# Launcher wrapper in /usr/bin
cat > "$STAGE_DIR/usr/bin/$PKG_NAME" <<'EOF'
#!/usr/bin/env bash
exec /opt/msmbooks/msm_books "$@"
EOF
chmod 0755 "$STAGE_DIR/usr/bin/$PKG_NAME"

# Desktop entry
cat > "$STAGE_DIR/usr/share/applications/${PKG_NAME}.desktop" <<'EOF'
[Desktop Entry]
Name=MsmBooks
GenericName=Urdu-to-Hindi Book Reader
Comment=Offline-first Urdu-to-Hindi Transliteration Book Reader & Builder by msm.movin
Exec=/usr/bin/msmbooks %u
Icon=msmbooks
Terminal=false
Type=Application
Categories=Education;Office;Utility;
Keywords=urdu;hindi;books;reader;transliteration;glossary;
StartupWMClass=com.msmmovin.msm_books
MimeType=x-scheme-handler/io.msm.msmbooks;
EOF
chmod 0644 "$STAGE_DIR/usr/share/applications/${PKG_NAME}.desktop"

# Generate multi-resolution PNG icons from SVG
CAIROSVG_BIN="${CAIROSVG_BIN:-$(command -v cairosvg || true)}"
if [[ -z "$CAIROSVG_BIN" && -x "$HOME/.local/bin/cairosvg" ]]; then
  CAIROSVG_BIN="$HOME/.local/bin/cairosvg"
fi
RSVG_BIN="$(command -v rsvg-convert || true)"

if [[ ( -n "$CAIROSVG_BIN" || -n "$RSVG_BIN" ) && -f "$SVG_ICON" ]]; then
  for sz in 32 48 64 128 256 512; do
    ICON_DIR="$STAGE_DIR/usr/share/icons/hicolor/${sz}x${sz}/apps"
    mkdir -p "$ICON_DIR"
    if [[ -n "$CAIROSVG_BIN" ]]; then
      "$CAIROSVG_BIN" "$SVG_ICON" --output-width "$sz" --output-height "$sz" -o "$ICON_DIR/${PKG_NAME}.png"
    else
      "$RSVG_BIN" -w "$sz" -h "$sz" "$SVG_ICON" -o "$ICON_DIR/${PKG_NAME}.png"
    fi
    cp "$ICON_DIR/${PKG_NAME}.png" "$ICON_DIR/com.msmmovin.msm_books.png"
    chmod 0644 "$ICON_DIR/${PKG_NAME}.png" "$ICON_DIR/com.msmmovin.msm_books.png"
  done
  cp "$STAGE_DIR/usr/share/icons/hicolor/256x256/apps/${PKG_NAME}.png" \
    "$STAGE_DIR/usr/share/pixmaps/${PKG_NAME}.png"
  cp "$STAGE_DIR/usr/share/icons/hicolor/256x256/apps/${PKG_NAME}.png" \
    "$STAGE_DIR/usr/share/pixmaps/com.msmmovin.msm_books.png"
  chmod 0644 \
    "$STAGE_DIR/usr/share/pixmaps/${PKG_NAME}.png" \
    "$STAGE_DIR/usr/share/pixmaps/com.msmmovin.msm_books.png"
fi

INSTALLED_SIZE=$(du -sk "$STAGE_DIR" | awk '{print $1}')

cat > "$STAGE_DIR/DEBIAN/control" <<EOF
Package: $PKG_NAME
Version: $PKG_VERSION
Section: education
Priority: optional
Architecture: $ARCH
Installed-Size: $INSTALLED_SIZE
Maintainer: AttitudeTopHacker <aattitudetophacker@gmail.com>
Depends: libc6, libgtk-3-0, libglib2.0-0
Description: MsmBooks - Offline Urdu-to-Hindi Transliteration Book Reader & Builder
 Native cross-platform Urdu-to-Hindi (Devanagari) book reader and creator
 workspace built with Flutter, Drift (SQLite), and Supabase by msm.movin.
EOF
chmod 0644 "$STAGE_DIR/DEBIAN/control"

cat > "$STAGE_DIR/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -f -t /usr/share/icons/hicolor 2>/dev/null || true
fi
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database /usr/share/applications 2>/dev/null || true
fi
exit 0
EOF
chmod 0755 "$STAGE_DIR/DEBIAN/postinst"

cat > "$STAGE_DIR/DEBIAN/postrm" <<'EOF'
#!/bin/sh
set -e
case "$1" in
  purge)
    rm -rf /opt/msmbooks 2>/dev/null || true
    ;;
  remove|upgrade|failed-upgrade|abort-install|abort-upgrade|disappear)
    ;;
esac
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -f -t /usr/share/icons/hicolor 2>/dev/null || true
fi
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database /usr/share/applications 2>/dev/null || true
fi
exit 0
EOF
chmod 0755 "$STAGE_DIR/DEBIAN/postrm"

chmod 0755 "$STAGE_DIR" "$STAGE_DIR/DEBIAN"
find "$STAGE_DIR" -type d -exec chmod 0755 {} +
dpkg-deb --build --root-owner-group "$STAGE_DIR" "$DEB_OUT"
rm -rf "$STAGE_DIR"

echo ".deb package ready at: $DEB_OUT"
