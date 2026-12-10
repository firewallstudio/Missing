#!/bin/bash
# Missing derleme betiği
#   ./build.sh                 → Missing.app oluşturur (bu Mac'in işlemcisi için)
#   ./build.sh --install       → eski GlassTab/AudioHop'u kapatır, /Applications'a kurar ve açar
#   ./build.sh --universal     → Apple Silicon + Intel (GitHub Actions bunu kullanır)
#   ./build.sh --version 2.3.0 → sürüm numarası (verilmezse VERSION dosyasından)
# İmza: SIGN_IDENTITY ortam değişkeni verilirse o sertifikayla, yoksa ad-hoc imzalanır.
set -euo pipefail
cd "$(dirname "$0")"

APP="Missing.app"
EXE="Missing"
ID="com.firewallstudio.audiotab"
VERSION="$(cat VERSION 2>/dev/null || echo 0.0.0)"
INSTALL=0
UNIVERSAL=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --install) INSTALL=1 ;;
    --universal) UNIVERSAL=1 ;;
    --version) VERSION="$2"; shift ;;
    *) echo "Bilinmeyen seçenek: $1"; exit 1 ;;
  esac
  shift
done

if ! command -v swiftc >/dev/null; then
  echo "❌ swiftc yok. Önce şunu çalıştır: xcode-select --install"
  exit 1
fi

xattr -cr . 2>/dev/null || true

# Mole'un Go programları (analyze, status): sabit sürüm, SHA-256 doğrulamalı, .cache/mole/ önbelleğinde
MOLE_GO="$(tools/fetch-mole.sh)" || { echo "❌ Mole'un Go programları alınamadı ya da doğrulanamadı (yukarıdaki mesaja bak)."; exit 1; }

# Command Line Tools 27.2'nin SDK'sındaki SwiftUI @State'i makro yaptı ama CLT makro eklentisini getirmiyor:
# eklenti yoksa ve SDK elle seçilmediyse bir önceki SDK ile derle (Xcode'da bu sorun yok)
DEV="$(xcode-select -p 2>/dev/null || true)"
if [[ -z "${SDKROOT:-}" && "$DEV" == */CommandLineTools ]] && ! ls "$DEV"/usr/lib/swift/host/plugins/libSwiftUIMacros* >/dev/null 2>&1; then
  for s in MacOSX26.5 MacOSX26 MacOSX15.5 MacOSX15; do
    if [[ -d "$DEV/SDKs/$s.sdk" ]]; then export SDKROOT="$DEV/SDKs/$s.sdk"; echo "ℹ︎ SDK: $s"; break; fi
  done
fi

BUILD="$(mktemp -d)"
trap 'rm -rf "$BUILD"' EXIT

compile() {   # $1 = mimari
  swiftc -O -wmo -swift-version 5 -parse-as-library \
    -target "$1-apple-macos13.0" \
    -framework AppKit -framework SwiftUI -framework Combine \
    -framework ApplicationServices -framework ServiceManagement \
    -framework CoreAudio -framework IOKit \
    -framework AVFoundation -framework AVKit -framework CoreMedia -framework CoreVideo \
    -framework ImageIO -framework UniformTypeIdentifiers -framework QuickLookThumbnailing -framework Security -framework Carbon -framework Quartz \
    -Xlinker -weak_framework -Xlinker ScreenCaptureKit \
    Sources/*.swift -o "$BUILD/$EXE-$1" 2> "$BUILD/errors-$1.txt"
}

# Dock'ta tutulunca klasör simgesini çizen eklenti
compile_tile() {   # $1 = mimari
  swiftc -O -swift-version 5 -parse-as-library -emit-library -module-name MissingDockTile \
    -target "$1-apple-macos13.0" -framework AppKit -framework UniformTypeIdentifiers \
    DockTile/DockTilePlugin.swift Sources/FilesDockIcon.swift -o "$BUILD/tile-$1" 2>> "$BUILD/errors-$1.txt"
}

fail() {
  echo ""
  echo "❌ Derleme başarısız. Aşağıdaki hatayı kopyalayıp Claude'a gönder:"
  echo "----------------------------------------------------------------"
  grep -E "error:" "$BUILD"/errors-*.txt | head -30 || head -60 "$BUILD"/errors-*.txt
  exit 1
}

if [[ $UNIVERSAL == 1 ]]; then
  echo "▶ Derleniyor (arm64 + x86_64, sürüm $VERSION)..."
  compile arm64 || fail
  compile x86_64 || fail
  compile_tile arm64 || fail
  compile_tile x86_64 || fail
  lipo -create "$BUILD/$EXE-arm64" "$BUILD/$EXE-x86_64" -output "$BUILD/$EXE"
  lipo -create "$BUILD/tile-arm64" "$BUILD/tile-x86_64" -output "$BUILD/tile"
else
  ARCH="$(uname -m)"
  echo "▶ Derleniyor ($ARCH, sürüm $VERSION)..."
  compile "$ARCH" || fail
  compile_tile "$ARCH" || fail
  mv "$BUILD/$EXE-$ARCH" "$BUILD/$EXE"
  mv "$BUILD/tile-$ARCH" "$BUILD/tile"
fi
# Simgeli kopya: donma / çökme kayıtlarındaki "Missing + 0x…" adreslerinin adları buradan çıkar (tools/symbolicate.sh)
if [[ -n "${SYMBOLS_DIR:-}" ]]; then
  mkdir -p "$SYMBOLS_DIR" && cp "$BUILD/$EXE" "$SYMBOLS_DIR/Missing-$VERSION"
fi
strip -x "$BUILD/$EXE" 2>/dev/null || true

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BUILD/$EXE" "$APP/Contents/MacOS/$EXE"
# Sesler vb. (Resources/ klasöründeki her şey)
if [[ -d Resources ]]; then cp -R Resources/. "$APP/Contents/Resources/"; fi
chmod +x "$APP/Contents/MacOS/$EXE"

# Mole (GPL-3.0, değiştirilmeden; Missing onu ayrı bir program olarak çalıştırır): Vendor/mole + Go programları
MOLE="$APP/Contents/Resources/mole"
cp -R Vendor/mole "$MOLE"
for p in analyze status; do
  if [[ $UNIVERSAL == 1 ]]; then
    lipo -create "$MOLE_GO/$p-darwin-arm64" "$MOLE_GO/$p-darwin-amd64" -output "$MOLE/bin/$p-go"
  else
    case "$(uname -m)" in arm64) MOLE_ARCH=arm64 ;; *) MOLE_ARCH=amd64 ;; esac
    cp "$MOLE_GO/$p-darwin-$MOLE_ARCH" "$MOLE/bin/$p-go"
  fi
  chmod 755 "$MOLE/bin/$p-go"   # lipo çıktısında çalıştırma izni olmuyor
done
# Missing'in Mole köprüsü (check-paths.sh, no-admin/sudo kalkanı; çalıştırma izinleri korunur)
cp -R Support/mole-bridge "$APP/Contents/Resources/mole-bridge"

TILE="$APP/Contents/PlugIns/MissingDockTile.docktileplugin"
mkdir -p "$TILE/Contents/MacOS"
cp "$BUILD/tile" "$TILE/Contents/MacOS/MissingDockTile"
cat > "$TILE/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>$ID.docktile</string>
  <key>CFBundleName</key><string>MissingDockTile</string>
  <key>CFBundleExecutable</key><string>MissingDockTile</string>
  <key>CFBundlePackageType</key><string>BNDL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>NSPrincipalClass</key><string>MissingDockTilePlugIn</string>
</dict>
</plist>
PLIST

BUILD_NUMBER="$(git rev-list --count HEAD 2>/dev/null || echo 1)"

# Missing Video: video düzenleyici ayrı program. Çalıştırılabilir dosya Missing'inkinin kopyası; paketin yerinden
# (Contents/Helpers/…app) düzenleyici kipinde açılır (Sources/VideoApp.swift). Kendi simgesi: tools/make-video-icon.sh
HELPER="$APP/Contents/Helpers/Missing Video.app"
HELPER_ID="$ID.video"
mkdir -p "$HELPER/Contents/MacOS" "$HELPER/Contents/Resources"
cp "$BUILD/$EXE" "$HELPER/Contents/MacOS/Missing Video"
chmod +x "$HELPER/Contents/MacOS/Missing Video"
mv "$APP/Contents/Resources/VideoAppIcon.icns" "$HELPER/Contents/Resources/VideoAppIcon.icns"
cat > "$HELPER/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>$HELPER_ID</string>
  <key>CFBundleName</key><string>Missing Video</string>
  <key>CFBundleDisplayName</key><string>Missing Video</string>
  <key>CFBundleExecutable</key><string>Missing Video</string>
  <key>CFBundleIconFile</key><string>VideoAppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.video</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSSupportsAutomaticGraphicsSwitching</key><true/>
</dict>
</plist>
PLIST

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>$ID</string>
  <key>CFBundleName</key><string>Missing</string>
  <key>CFBundleDisplayName</key><string>Missing</string>
  <key>CFBundleExecutable</key><string>$EXE</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>NSDockTilePlugIn</key><string>MissingDockTile.docktileplugin</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSAudioCaptureUsageDescription</key><string>Ekolayzır sistemin sesini işleyip hoparlöre geri verir; hiçbir şey kaydedilmez · The equalizer processes system audio and plays it back to your speakers; nothing is recorded</string>
  <key>NSAppleEventsUsageDescription</key><string>Finder'da açık klasörde arama; Temizlik'te kaldırılan uygulamanın giriş öğesini System Events ile silme, kalıntıları Finder ile Çöp Sepeti'ne taşıma için · To search inside the folder open in Finder, and when Cleanup uninstalls an app, to remove its login item through System Events and move leftovers to the Trash through Finder</string>
  <key>NSLocalNetworkUsageDescription</key><string>Dosyalar'daki Ağ sayfası yerel ağdaki paylaşım yapan bilgisayarları bulur · The Network page in Files finds computers sharing files on your local network</string>
  <key>NSBonjourServices</key><array><string>_smb._tcp</string><string>_afpovertcp._tcp</string></array>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSSupportsAutomaticGraphicsSwitching</key><true/>
  <key>CFBundleDocumentTypes</key>
  <array>
    <dict>
      <key>CFBundleTypeName</key><string>Folder</string>
      <key>CFBundleTypeRole</key><string>Viewer</string>
      <key>LSHandlerRank</key><string>Alternate</string>
      <key>LSItemContentTypes</key><array><string>public.folder</string></array>
    </dict>
  </array>
</dict>
</plist>
PLIST

xattr -cr "$APP"
if [[ -n "${SIGN_IDENTITY:-}" ]]; then
  echo "▶ İmzalanıyor (sertifika)..."
  codesign --force --sign "$SIGN_IDENTITY" --timestamp=none "$TILE"
  for p in analyze status; do codesign --force --sign "$SIGN_IDENTITY" --identifier "$ID.mole.$p" --timestamp=none "$MOLE/bin/$p-go"; done
  codesign --force --sign "$SIGN_IDENTITY" --identifier "$HELPER_ID" --timestamp=none "$HELPER"   # içten dışa: önce yardımcı
  codesign --force --sign "$SIGN_IDENTITY" --identifier "$ID" --timestamp=none "$APP"
else
  codesign --force --sign - "$TILE"
  for p in analyze status; do codesign --force --sign - --identifier "$ID.mole.$p" "$MOLE/bin/$p-go"; done
  codesign --force --sign - --identifier "$HELPER_ID" "$HELPER"
  codesign --force --sign - --identifier "$ID" "$APP"
fi
{ codesign --verify --strict "$HELPER" && codesign --verify --deep --strict "$APP"; } || { echo "❌ İmza doğrulanamadı"; exit 1; }
echo "✔ İmza tamam"

if [[ $INSTALL == 1 ]]; then
  # Eski uygulamalar aynı kısayolları yakalamaya çalışmasın
  pkill -x GlassTab 2>/dev/null || true
  pkill -x AudioHop 2>/dev/null || true
  pkill -x AudioTab 2>/dev/null || true
  pkill -x Missing 2>/dev/null || true
  sleep 0.5
  rm -rf "/Applications/$APP" /Applications/AudioTab.app
  cp -R "$APP" /Applications/
  rm -rf "$APP"   # proje klasöründe ikinci bir kopya kalmasın (Spotlight / Launchpad'de çift görünmesin)
  open "/Applications/$APP"
  echo ""
  echo "✅ /Applications/$APP kuruldu ve açıldı."
  for old in GlassTab AudioHop; do
    if [[ -d "/Applications/$old.app" ]]; then
      echo "⚠️  /Applications/$old.app hâlâ duruyor. Girişte açılıp çakışmasın diye çöpe at."
    fi
  done
else
  echo ""
  echo "✅ Hazır: $APP (sürüm $VERSION)"
fi
