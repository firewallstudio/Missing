#!/bin/bash
# Missing · Mole köprüsü · check-paths.sh
#
# This file is part of Missing's Mole bridge. Because it sources Mole's
# GPL-3.0 shell library (https://github.com/tw93/Mole), this file is licensed
# under the GNU General Public License, version 3 or (at your option) any later
# version (GPL-3.0-or-later). See LICENSE-NOTE.md next to it.
#
# Ne yapar: Silinmek üzere seçilen yolları Mole'un kendi kontrollerinden geçirir
# ve her yol için bir karar yazar. HİÇBİR ŞEY SİLMEZ, TAŞIMAZ. Çöp Sepeti'ne
# taşımayı Missing kendisi (FileManager.trashItem) yapar; Mole'un çöp modu sıradan
# kullanıcı dosyalarında Finder'a AppleScript gönderdiği için kullanılmaz.
#
# Kullanım:  check-paths.sh <mole-dizini> <clean|purge>
#   stdin : NUL ile ayrılmış mutlak yollar
#   stdout: her yol için NUL ile biten bir kayıt, alanlar TAB ile ayrılır, yol en sonda:
#             OK<TAB>-<TAB><yol>
#             SKIP<TAB><neden><TAB><yol>
#             FAIL<TAB><neden><TAB><yol>
#   Mole'un kendi çıktıları stderr'e yönlendirilir; stdout yalnız kayıtlar içindir.
# Çıkış kodu: 0 tüm yollar işlendi · 2 kullanım hatası · 3 Mole kütüphanesi yüklenemedi
#             4 beyaz liste / purge ayarı okunamadı
# Bash 3.2 uyumlu.

MOLE_DIR="${1:-}"
MODE="${2:-}"

# Kayıtlar için asıl stdout'u fd 3'e al; geri kalan her şey stderr'e gitsin.
exec 3>&1 1>&2

if [[ -z "$MOLE_DIR" || ! -f "$MOLE_DIR/lib/core/common.sh" ]]; then
    echo "check-paths: Mole directory not found" >&2
    exit 2
fi
case "$MODE" in
    clean | purge) ;;
    *)
        echo "check-paths: mode must be clean or purge" >&2
        exit 2
        ;;
esac
if [[ "${EUID:-0}" -eq 0 ]]; then
    echo "check-paths: refusing to run as root" >&2
    exit 2
fi

# Mole'un kütüphanesi yüklenirken hata olursa kayıt yazmadan çık.
# shellcheck disable=SC1090,SC1091
if ! source "$MOLE_DIR/lib/core/common.sh"; then
    exit 3
fi
# common.sh 'set -euo pipefail' açar; tek bir kontrolün hatası betiği düşürmesin.
set +e
set -u

if [[ "$MODE" == "purge" ]]; then
    _PURGE_DISCOVERY_SILENT=1
    # shellcheck disable=SC1090,SC1091
    if ! source "$MOLE_DIR/lib/clean/project.sh"; then
        exit 3
    fi
    set +e
    set -u
    export MOLE_CURRENT_COMMAND=purge
else
    export MOLE_CURRENT_COMMAND=clean
fi

if ! load_mole_whitelist "$HOME"; then
    exit 4
fi
if [[ "$MODE" == "purge" && ${#PURGE_SEARCH_PATHS[@]} -eq 0 ]]; then
    exit 4
fi

# Açık dosya taraması (lsof) için Mole yetkisiz durumda sudo'ya düşebilir
# ("sudo -n lsof"). Missing hiçbir zaman sudo kullanmaz: kipi yalnız doğrudan
# lsof ile belirle; o yetmezse "bilinmiyor" kalır ve Mole'un kendisi gibi
# şüpheli öğeyi tutar.
if declare -F _mole_complete_lsof_mode > /dev/null 2>&1; then
    MOLE_TEST_NO_AUTH=1 _mole_complete_lsof_mode > /dev/null 2>&1 || true
    [[ -n "${_MOLE_COMPLETE_LSOF_MODE:-}" ]] || _MOLE_COMPLETE_LSOF_MODE=unknown
fi

emit() {
    # $1 durum, $2 neden, $3 yol
    printf '%s\t%s\t%s\0' "$1" "$2" "$3" >&3
}

validation_reason_code() {
    case "${_MOLE_VALIDATION_REASON:-}" in
        "live user cache" | "active or unknown SQLite database" | "active or unknown download") echo "in-use" ;;
        "invalid path") echo "invalid" ;;
        *) echo "protected" ;;
    esac
}

check_one() {
    local path="$1" rc=0

    if [[ -z "$path" || "$path" != /* ]]; then
        emit SKIP invalid "$path"
        return 0
    fi
    if [[ ! -e "$path" && ! -L "$path" ]]; then
        emit SKIP missing "$path"
        return 0
    fi

    # Clean satırlarında Mole önce bu üç kontrolü yapar (bin/clean.sh _safe_clean_impl).
    if [[ "$MODE" == "clean" ]]; then
        rc=0
        should_protect_path "$path" || rc=$?
        if [[ $rc -eq 0 ]]; then
            emit SKIP protected "$path"
            return 0
        fi
    fi

    rc=0
    is_path_whitelisted "$path" || rc=$?
    if [[ $rc -eq 0 ]]; then
        emit SKIP whitelisted "$path"
        return 0
    fi

    rc=0
    holds_compiled_model_cache "$path" 2> /dev/null || rc=$?
    if [[ $rc -eq 0 ]]; then
        emit SKIP compiled-model-cache "$path"
        return 0
    fi

    # safe_remove'un son kontrolü: mutlak yol, '..' yok, kontrol karakteri yok,
    # kritik sistem yolu değil, korunan yol değil, sembolik bağ ve üst dizin
    # bağı kontrolü, çalışan uygulamanın canlı önbelleği, açık SQLite / indirme.
    _MOLE_VALIDATION_REASON=""
    rc=0
    validate_path_for_deletion "$path" 2> /dev/null || rc=$?
    if [[ $rc -ge 128 ]]; then
        emit FAIL cancelled "$path"
        return 0
    fi
    if [[ $rc -ne 0 ]]; then
        emit SKIP "$(validation_reason_code)" "$path"
        return 0
    fi

    rc=0
    _mole_user_sink_refuses_on_ownership "$path" || rc=$?
    if [[ $rc -eq 0 ]]; then
        emit SKIP not-owned "$path"
        return 0
    fi

    # Chromium / Electron profilinin SingletonLock'u canlı bir süreci gösteriyorsa dokunma.
    if declare -F app_support_path_held_by_singleton > /dev/null 2>&1; then
        rc=0
        app_support_path_held_by_singleton "$path" || rc=$?
        if [[ $rc -eq 0 ]]; then
            emit SKIP in-use "$path"
            return 0
        fi
    fi

    if [[ "$MODE" == "purge" ]]; then
        rc=0
        is_safe_configured_purge_artifact "$path" || rc=$?
        if [[ $rc -ne 0 ]]; then
            emit SKIP outside-purge-roots "$path"
            return 0
        fi
        # Tarama anında eski olan öğe bu arada kullanılmaya başladıysa tut.
        rc=0
        purge_target_activity_still_safe "$path" old || rc=$?
        if [[ $rc -ge 128 ]]; then
            emit FAIL cancelled "$path"
            return 0
        fi
        if [[ $rc -ne 0 ]]; then
            emit SKIP recently-modified "$path"
            return 0
        fi
        PURGE_PROTECTION_UNVERIFIED=false
        PURGE_PROTECTION_REASON=""
        rc=0
        is_protected_purge_artifact "$path" || rc=$?
        if [[ $rc -gt 128 ]]; then
            emit FAIL cancelled "$path"
            return 0
        fi
        if [[ $rc -eq 0 ]]; then
            if [[ "${PURGE_PROTECTION_UNVERIFIED:-false}" == "true" ]]; then
                emit SKIP unverified "$path"
            elif [[ "${PURGE_PROTECTION_REASON:-}" == "in_use" ]]; then
                emit SKIP in-use "$path"
            else
                emit SKIP purge-protected "$path"
            fi
            return 0
        fi
    fi

    emit OK - "$path"
}

while IFS= read -r -d '' item; do
    check_one "$item"
done

if declare -F cleanup_temp_files > /dev/null 2>&1; then
    cleanup_temp_files > /dev/null 2>&1 || true
fi
exit 0
