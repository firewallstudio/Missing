#!/bin/bash
# Missing sürümünü yerelde imzalar ve GitHub Releases'e yayınlar.
#   ./release.sh            → VERSION'daki sürümü derle, imzala, doğrula, yayınla
#   ./release.sh --dry-run  → her şeyi yap ama yayınlama (Missing.zip proje klasöründe kalır)
#
# Gerekenler:
#   - Anahtar Zinciri'nde "Missing Code Signing" kimliği (signing-secrets/Missing.p12)
#   - gh (GitHub CLI), firewallstudio/Missing'e yazma yetkisi
#   - VERSION, CHANGELOG.md ve Sources/Changelog.swift güncel, commit'lenmiş ve push edilmiş
set -euo pipefail
cd "$(dirname "$0")"

REPO="firewallstudio/Missing"
IDENTITY="Missing Code Signing"
DRY=0
[[ "${1:-}" == "--dry-run" ]] && DRY=1

VERSION="$(tr -d '[:space:]' < VERSION)"
TAG="v$VERSION"
fail() { echo "❌ $*" >&2; exit 1; }

[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "Geçersiz VERSION: $VERSION"
command -v gh >/dev/null || fail "gh yok: brew install gh"
security find-identity -p codesigning | grep -q "\"$IDENTITY\"" \
  || security find-identity | grep -q "\"$IDENTITY\"" \
  || fail "Anahtar Zinciri'nde \"$IDENTITY\" yok. signing-secrets/Missing.p12 dosyasını çift tıklayıp ekle."

# Kod GitHub'dakiyle aynı olmalı: yayın, tag'in gösterdiği commit'ten derlenir
[[ -z "$(git status --porcelain -- Sources build.sh VERSION CHANGELOG.md Resources Vendor tools Support)" ]] \
  || fail "Commit'lenmemiş değişiklik var. Önce commit'le ve push et."
git fetch -q origin main --tags
[[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] || fail "Yerel main ile origin/main farklı. Önce push et (ya da pull)."
grep -q "^## $VERSION\$" CHANGELOG.md || fail "CHANGELOG.md'de \"## $VERSION\" başlığı yok."
grep -q "version: \"$VERSION\"" Sources/Changelog.swift || fail "Sources/Changelog.swift'te $VERSION kaydı yok."
if [[ $DRY == 0 ]] && gh release view "$TAG" -R "$REPO" >/dev/null 2>&1; then
  fail "$TAG zaten yayında."
fi

# Tag yoksa oluştur ve gönder
if ! git rev-parse -q --verify "refs/tags/$TAG" >/dev/null; then
  git tag "$TAG"
  echo "▶ $TAG oluşturuldu"
fi
[[ "$(git rev-parse "$TAG^{commit}")" == "$(git rev-parse HEAD)" ]] || fail "$TAG başka bir commit'i gösteriyor."
if [[ $DRY == 0 ]]; then git push -q origin "$TAG" 2>/dev/null || true; fi

# Derle ve imzala
SIGN_IDENTITY="$IDENTITY" SYMBOLS_DIR="$PWD/symbols" ./build.sh --universal --version "$VERSION"

# Güncelleyicinin ve install.sh'in kuralıyla doğrula
REQ="$(sed -n "s/^REQ='\(.*\)'$/\1/p" install.sh)"
[[ -n "$REQ" ]] || fail "install.sh'te REQ bulunamadı."
codesign --verify --deep --strict -R "=$REQ" Missing.app || fail "İmza, güncelleyicinin kuralına uymuyor."
[[ "$(defaults read "$PWD/Missing.app/Contents/Info.plist" CFBundleShortVersionString)" == "$VERSION" ]] || fail "Paketteki sürüm $VERSION değil."
echo "✔ İmza doğrulandı ($IDENTITY)"

# Gömülü Mole: betikler yerinde, iki Go programı iki mimaride ve aynı sertifikayla imzalı
MOLE="Missing.app/Contents/Resources/mole"
[[ -x "$MOLE/mole" && -f "$MOLE/LICENSE" ]] || fail "Pakette Mole yok ($MOLE/mole, LICENSE)."
for p in analyze status; do
  ARCHS="$(lipo -archs "$MOLE/bin/$p-go" 2>/dev/null || true)"
  [[ " $ARCHS " == *" arm64 "* && " $ARCHS " == *" x86_64 "* ]] || fail "Mole $p-go iki mimarili değil ($ARCHS)."
  codesign --verify --strict -R "=${REQ#*and }" "$MOLE/bin/$p-go" || fail "Mole $p-go imzası geçersiz ya da başka sertifikayla."
done
B="Missing.app/Contents/Resources/mole-bridge"
[[ -f "$B/check-paths.sh" && -x "$B/no-admin/sudo" ]] || fail "Pakette Mole köprüsü eksik ($B/check-paths.sh, no-admin/sudo çalıştırılabilir olmalı)."
echo "✔ Mole gömülü ($(sed -n 's/^tag=//p' "$MOLE/VERSION"))"

# Missing Video (düzenleyici ayrı program): yerinde, sürümü aynı, iki mimarili, kendi kimliği ve aynı sertifikayla imzalı
H="Missing.app/Contents/Helpers/Missing Video.app"
HID="com.firewallstudio.audiotab.video"
[[ -x "$H/Contents/MacOS/Missing Video" && -f "$H/Contents/Resources/VideoAppIcon.icns" ]] || fail "Pakette Missing Video yok ya da eksik ($H)."
[[ "$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$H/Contents/Info.plist")" == "$HID" ]] || fail "Missing Video'nun kimliği $HID değil."
[[ "$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$H/Contents/Info.plist")" == "$VERSION" ]] || fail "Missing Video'nun sürümü $VERSION değil."
ARCHS="$(lipo -archs "$H/Contents/MacOS/Missing Video" 2>/dev/null || true)"
[[ " $ARCHS " == *" arm64 "* && " $ARCHS " == *" x86_64 "* ]] || fail "Missing Video iki mimarili değil ($ARCHS)."
codesign --verify --strict -R "=identifier \"$HID\" and ${REQ#*and }" "$H" || fail "Missing Video'nun imzası geçersiz ya da başka sertifikayla."
echo "✔ Missing Video gömülü"

# Temiz zip: ._ / __MACOSX olmasın (düz unzip ile açınca imza bozulmasın)
rm -f Missing.zip
xattr -cr Missing.app
ditto -c -k --norsrc --noextattr --noqtn --keepParent Missing.app Missing.zip
if unzip -Z1 Missing.zip | grep -qE '(^|/)\._|__MACOSX|\.DS_Store'; then fail "Zip'te ._ / __MACOSX / .DS_Store var."; fi
CHECK="$(mktemp -d)"
trap 'rm -rf "$CHECK"' EXIT
unzip -q Missing.zip -d "$CHECK"
codesign --verify --deep --strict -R "=$REQ" "$CHECK/Missing.app" || fail "Zip'ten açılan uygulamanın imzası geçersiz."
echo "✔ Missing.zip hazır ($(du -h Missing.zip | cut -f1 | tr -d ' '))"

if [[ $DRY == 1 ]]; then
  echo "ℹ︎ --dry-run: yayınlanmadı. Missing.app ve Missing.zip proje klasöründe."
  exit 0
fi

# Notlar: CHANGELOG.md'deki bu sürümün maddeleri
PREV="$(git describe --tags --abbrev=0 "$TAG^" 2>/dev/null || true)"
NOTES="$(mktemp)"
awk -v v="## $VERSION" '$0==v {on=1; next} on && /^## / {exit} on {print}' CHANGELOG.md | sed '/^[[:space:]]*$/d' > "$NOTES"
if [[ -n "$PREV" ]]; then
  printf '\n**Full Changelog**: https://github.com/%s/compare/%s...%s\n' "$REPO" "$PREV" "$TAG" >> "$NOTES"
fi

gh release create "$TAG" Missing.zip -R "$REPO" --verify-tag --title "Missing $VERSION" --notes-file "$NOTES"
rm -f "$NOTES"
rm -rf Missing.app Missing.zip
echo "✅ Missing $VERSION yayında: https://github.com/$REPO/releases/tag/$TAG"
