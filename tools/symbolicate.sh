#!/bin/bash
# Tanılama kayıtlarındaki (~/Library/Logs/Missing/hang-…, cpu-…) "Missing + 0x…" adreslerini fonksiyon adına çevirir.
#   tools/symbolicate.sh <kayıt dosyası> [simgeli program]
# Simgeli program verilmezse symbols/Missing-<sürüm> aranır (release.sh her yayında oraya koyar).
# Yoksa o sürümün etiketinde üret:  git checkout v<sürüm> && SYMBOLS_DIR=symbols ./build.sh --universal --version <sürüm>
set -euo pipefail
cd "$(dirname "$0")/.."
REPORT="${1:?kullanım: tools/symbolicate.sh <kayıt dosyası> [simgeli program]}"
VERSION="$(sed -n '1s/^Missing \([0-9.]*\) .*/\1/p' "$REPORT")"
ARCH="$(sed -n '1s/.* · \(arm64\|x86_64\) · .*/\1/p' "$REPORT")"
BIN="${2:-symbols/Missing-$VERSION}"
[[ -f "$BIN" ]] || { echo "Simgeli program yok: $BIN" >&2; exit 1; }
python3 - "$REPORT" "$BIN" "${ARCH:-arm64}" <<'PY'
import re, subprocess, sys
report, binary, arch = sys.argv[1:4]
lines = open(report, encoding="utf-8").read().split("\n")
pat = re.compile(r"(Missing(?: Video)? \+ 0x([0-9a-f]+))(  ~\S+ \+ \d+)?")
offs = sorted({m.group(2) for l in lines for m in pat.finditer(l)})
names = {}
if offs:
    base = 0x100000000
    out = subprocess.run(["atos", "-o", binary, "-arch", arch, "-l", hex(base)] + [hex(base + int(o, 16)) for o in offs],
                         capture_output=True, text=True).stdout
    dem = subprocess.run(["xcrun", "swift-demangle"], input=out, capture_output=True, text=True).stdout or out
    for o, n in zip(offs, dem.split("\n")):
        names[o] = re.sub(r" \(in [^)]*\)", "", n).strip()
for l in lines:
    print(pat.sub(lambda m: m.group(1) + "  " + names.get(m.group(2), "?"), l))
PY
