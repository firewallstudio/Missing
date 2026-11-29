#!/bin/bash
# Mole (https://github.com/tw93/Mole, GPL-3.0) için yardımcı betik.
#
#   tools/fetch-mole.sh
#       Sabitlenmiş sürümün Go programlarını (analyze, status; arm64 + amd64) GitHub
#       Releases'ten indirir, aşağıdaki SHA-256 değerleriyle doğrular ve
#       .cache/mole/<tag>/ klasörüne koyar (git'e girmez). Önbellek tam ve doğruysa
#       ağa çıkmaz. Başarılı olunca sadece önbellek klasörünün yolunu stdout'a yazar
#       (build.sh bunu kullanır); mesajlar stderr'e gider.
#       Sadece macOS'ta hazır gelen araçlar: curl, shasum.
#
#   tools/fetch-mole.sh --vendor <tag>
#       Vendor/mole/ klasörünü upstream'in <tag> sürümüyle yeniler (mole, mo, bin/,
#       lib/, LICENSE; değiştirmeden) ve VERSION'ı yazar. git gerekir. Normal derlemede
#       ASLA çalışmaz, elle çalıştırılır. Sonra:
#         1) aşağıdaki MOLE_TAG ve pin() değerlerini yazdırılan SHA256SUMS satırlarıyla güncelle,
#         2) Vendor/mole/THIRD-PARTY.md'yi yeni go.mod'a göre gözden geçir,
#         3) ./build.sh ile derleyip dene.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
UPSTREAM="https://github.com/tw93/Mole"
MOLE_TAG="V1.75.0"

# Resmî SHA256SUMS'tan (V1.75.0); değişirse derleme durur
pin() {
  case "$1" in
    analyze-darwin-arm64) echo cd77afd34afc4ee05363b0844fbc1c1939cad84b4b9270b87d49d08c7ea41ebf ;;
    analyze-darwin-amd64) echo a3cf39230d89dc2153a1b9a2e5309c32a7d0158bd8101f4e2fb128f2fb59c037 ;;
    status-darwin-arm64)  echo 211072093ac1e0472fad1ecfcff40190ce11ea0a0e23217566ad8c3b8024b056 ;;
    status-darwin-amd64)  echo 8dd3cfab8404b272bbc47db8351b8a689418fed640ce6245fbed62b83bc481d2 ;;
    *) return 1 ;;
  esac
}
ASSETS="analyze-darwin-arm64 analyze-darwin-amd64 status-darwin-arm64 status-darwin-amd64"

say() { echo "$*" >&2; }
die() { echo "❌ Mole: $*" >&2; exit 1; }
sha() { shasum -a 256 "$1" | cut -d' ' -f1; }

vendor() {   # $1 = tag
  local tag="$1" dst="$ROOT/Vendor/mole" commit
  command -v git >/dev/null || die "git yok."
  tmp="$(mktemp -d)"   # global: trap çıkışta da görsün
  trap 'rm -rf "$tmp"' EXIT
  say "▶ $UPSTREAM @ $tag indiriliyor..."
  git -c advice.detachedHead=false clone -q --depth 1 --branch "$tag" "$UPSTREAM.git" "$tmp/src" || die "$tag klonlanamadı."
  commit="$(git -C "$tmp/src" rev-parse HEAD)"
  [[ -f "$tmp/src/mole" && -d "$tmp/src/bin" && -d "$tmp/src/lib" && -f "$tmp/src/LICENSE" ]] \
    || die "$tag beklenen düzende değil (mole, bin/, lib/, LICENSE)."
  mkdir -p "$dst"
  rm -rf "$dst/bin" "$dst/lib" "$dst/mole" "$dst/mo" "$dst/LICENSE"
  mkdir -p "$dst/bin"
  cp -p "$tmp/src/mole" "$tmp/src/LICENSE" "$dst/"
  if [[ -f "$tmp/src/mo" ]]; then cp -p "$tmp/src/mo" "$dst/"; fi
  cp -p "$tmp/src"/bin/*.sh "$dst/bin/"
  cp -Rp "$tmp/src/lib" "$dst/lib"
  printf 'tag=%s\ncommit=%s\nsource=%s/tree/%s\n' "$tag" "$commit" "$UPSTREAM" "$commit" > "$dst/VERSION"
  say "✔ Vendor/mole → $tag ($commit)"
  say ""
  say "Şimdi tools/fetch-mole.sh içinde MOLE_TAG=\"$tag\" yap ve pin() değerlerini şu satırlarla güncelle:"
  curl -fsSL "$UPSTREAM/releases/download/$tag/SHA256SUMS" | grep -E ' (analyze|status)-darwin-(arm64|amd64)$' >&2 \
    || say "⚠️  $tag için SHA256SUMS indirilemedi; değerleri sürüm sayfasından al."
  say "Ayrıca Vendor/mole/THIRD-PARTY.md'yi $tag'in go.mod'una göre gözden geçir."
}

fetch() {
  local cache="$ROOT/.cache/mole/$MOLE_TAG" vtag a want f got
  vtag="$(sed -n 's/^tag=//p' "$ROOT/Vendor/mole/VERSION" 2>/dev/null || true)"
  [[ "$vtag" == "$MOLE_TAG" ]] \
    || die "Vendor/mole/VERSION ($vtag) ile tools/fetch-mole.sh ($MOLE_TAG) aynı sürüm değil."
  mkdir -p "$cache"
  for a in $ASSETS; do
    want="$(pin "$a")"
    f="$cache/$a"
    if [[ -f "$f" && "$(sha "$f")" == "$want" ]]; then continue; fi
    rm -f "$f" "$f.part"
    say "▶ Mole $MOLE_TAG: $a indiriliyor..."
    curl -fsSL --retry 2 --connect-timeout 20 -o "$f.part" "$UPSTREAM/releases/download/$MOLE_TAG/$a" \
      || { rm -f "$f.part"; die "$a indirilemedi (internet yok mu?). Önbellek: $cache"; }
    got="$(sha "$f.part")"
    if [[ "$got" != "$want" ]]; then
      rm -f "$f.part"
      die "$a SHA-256 tutmuyor! beklenen $want, gelen $got. Dosya kullanılmadı."
    fi
    mv "$f.part" "$f"
  done
  echo "$cache"
}

case "${1:-}" in
  "") fetch ;;
  --vendor) [[ -n "${2:-}" ]] || die "Kullanım: tools/fetch-mole.sh --vendor <tag>"; vendor "$2" ;;
  *) die "Bilinmeyen seçenek: $1 (kullanım: tools/fetch-mole.sh [--vendor <tag>])" ;;
esac
