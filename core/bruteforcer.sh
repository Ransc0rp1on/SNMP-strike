#!/bin/bash
# core/bruteforcer.sh
# Author: V3CTARUS
# Version: 2.0.0

_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_PROJECT_DIR="$(cd "$_MODULE_DIR/.." && pwd)"
source "$_MODULE_DIR/../lib/terminal.sh"
source "$_MODULE_DIR/../lib/network.sh"

SNMP_TIMEOUT="${SNMP_TIMEOUT:-2}"
if ! validate_integer "$SNMP_TIMEOUT" 1 30; then
    SNMP_TIMEOUT=2
fi

# Test one community string. Prints the working SNMP version on success.
_test_community() {
    local target=$1
    local community=$2
    local output

    output=$(timeout "$SNMP_TIMEOUT" snmpwalk -v2c -t 1 -r 0 -c "$community" "$target" .1.3.6.1.2.1.1.1.0 2>/dev/null) || true
    if [ -n "$output" ]; then
        printf 'SNMPv2c'
        return 0
    fi

    output=$(timeout "$SNMP_TIMEOUT" snmpwalk -v1 -t 1 -r 0 -c "$community" "$target" .1.3.6.1.2.1.1.1.0 2>/dev/null) || true
    if [ -n "$output" ]; then
        printf 'SNMPv1'
        return 0
    fi
    return 1
}

# Append a valid community to the result file. Safe for concurrent workers:
# arguments are positional and never re-parsed by a shell.
_worker_test_community() {
    local target=$1
    local valid_file=$2
    local community=$3
    local version

    community="${community%$'\r'}"
    if [ -z "$community" ] || [[ "$community" =~ ^[[:space:]]*$ ]]; then
        return 0
    fi
    if ! validate_community_string "$community"; then
        return 0
    fi

    if version=$(_test_community "$target" "$community"); then
        printf '%s (%s)\n' "$community" "$version" >> "$valid_file"
        printf '%b[+]%b VALID: %s (%s)\n' "$NEON_GREEN" "$NC" "$community" "$version"
        return 0
    fi
    return 1
}

# List bundled wordlists with entry counts and descriptions.
list_wordlists() {
    local root=$1
    local wl_dir="$root/wordlists"
    local idx=1
    local f base count desc
    local -a files=()

    if [ ! -d "$wl_dir" ]; then
        error_msg "Wordlist directory not found: $wl_dir"
        return 1
    fi

    for f in "$wl_dir/common_communities.txt" "$wl_dir/extended_communities.txt" \
             "$wl_dir/vendor_communities.txt" "$wl_dir/generated_communities.txt" \
             "$wl_dir/mega_communities.txt"; do
        [ -f "$f" ] && files+=("$f")
    done
    while IFS= read -r f; do
        [ -n "$f" ] || continue
        local already=0 known
        for known in "${files[@]}"; do
            [ "$f" = "$known" ] && already=1 && break
        done
        [ "$already" -eq 0 ] && files+=("$f")
    done < <(find "$wl_dir" -maxdepth 1 -type f -name '*.txt' 2>/dev/null | sort)

    printf '\n%bAvailable wordlists:%b\n' "$BOLD$NEON_CYAN" "$NC"
    for f in "${files[@]}"; do
        base="$(basename "$f")"
        count=$(grep -cve '^[[:space:]]*$' "$f" 2>/dev/null) || count=0
        case "$base" in
            common_communities.txt)    desc="fast curated defaults" ;;
            extended_communities.txt)  desc="broad role/org/service names" ;;
            vendor_communities.txt)    desc="vendor and device defaults" ;;
            generated_communities.txt) desc="base + suffix pattern variants" ;;
            mega_communities.txt)      desc="all bundled lists merged (large)" ;;
            *)                          desc="custom wordlist" ;;
        esac
        printf '  %b[%d]%b %-28s %b%5s entries%b  %b%s%b\n' \
            "$NEON_GREEN" "$idx" "$NC" "$base" "$YELLOW" "$count" "$NC" "$DIM" "$desc" "$NC"
        idx=$((idx + 1))
    done
    printf '  %b[c]%b Custom wordlist path\n' "$NEON_GREEN" "$NC"
    printf '  %b[b]%b Back\n' "$NEON_PURPLE" "$NC"
    printf '\n'
    # Store for the selector (global array).
    _WORDLIST_FILES=("${files[@]}")
}

# Interactive wordlist selector. Sets SELECTED_WORDLIST on success.
choose_wordlist() {
    local root=${1:-$_PROJECT_DIR}
    local choice custom total
    SELECTED_WORDLIST=""
    list_wordlists "$root" || return 1
    total=${#_WORDLIST_FILES[@]}
    printf '%b[?]%b Select wordlist [1-%d, c, b]: ' "$YELLOW" "$NC" "$total"
    read -r choice || return 1
    case "$choice" in
        b|B|"")
            return 1
            ;;
        c|C)
            printf 'Enter custom wordlist path: '
            read -r custom || return 1
            custom="${custom/#\~/$HOME}"
            if [ ! -f "$custom" ] || [ ! -r "$custom" ]; then
                error_msg "Wordlist file not found or not readable: $custom"
                return 1
            fi
            custom_count=$(grep -cve '^[[:space:]]*$' "$custom" 2>/dev/null) || custom_count=0
            if [ "$custom_count" -eq 0 ]; then
                error_msg "Custom wordlist is empty: $custom"
                return 1
            fi
            SELECTED_WORDLIST="$custom"
            return 0
            ;;
        *)
            if [[ "$choice" =~ ^[0-9]+$ ]] && (( 10#$choice >= 1 && 10#$choice <= total )); then
                SELECTED_WORDLIST="${_WORDLIST_FILES[$((10#$choice - 1))]}"
                return 0
            fi
            error_msg "Invalid wordlist selection."
            return 1
            ;;
    esac
}

brute_force_community() {
    local target=$1
    local wordlist=$2
    local threads=${3:-1}
    local found=0
    local count=0
    local total=0
    local community version progress start_time elapsed
    local valid_file

    if ! validate_ip "$target"; then
        error_msg "Invalid target IP: $target"
        return 1
    fi
    if ! validate_integer "$threads" 1 50; then
        error_msg "Threads must be between 1 and 50."
        return 1
    fi
    if [ ! -f "$wordlist" ] || [ ! -r "$wordlist" ]; then
        error_msg "Wordlist file not found or not readable: $wordlist"
        return 1
    fi

    if [ "$threads" -gt 1 ]; then
        parallel_bruteforce "$target" "$wordlist" "$threads"
        return $?
    fi

    draw_header "SNMP BRUTE-FORCE"
    info_msg "Target: $target | Workers: 1 | Timeout: ${SNMP_TIMEOUT}s"

    total=$(wc -l < "$wordlist" 2>/dev/null || echo 0)
    if [ -z "$total" ] || [ "$total" -eq 0 ]; then
        error_msg "Wordlist is empty or invalid"
        return 1
    fi

    echo -e "  Wordlist: ${CYAN}$wordlist${NC} ($total entries)"
    echo "------------------------------------------------------------"

    umask 077
    mkdir -p "$_PROJECT_DIR/outputs"
    chmod 700 "$_PROJECT_DIR/outputs" 2>/dev/null || true
    valid_file="$_PROJECT_DIR/outputs/valid_communities_$(date +%s)_$$.txt"
    : > "$valid_file"
    chmod 600 "$valid_file"
    LAST_VALID_FILE="$valid_file"

    start_time=$SECONDS
    while IFS= read -r community || [ -n "$community" ]; do
        ((count++)) || true
        community="${community%$'\r'}"
        if [ -z "$community" ] || [[ "$community" =~ ^[[:space:]]*$ ]]; then
            continue
        fi
        if ! validate_community_string "$community"; then
            continue
        fi
        progress=$((count * 100 / total))
        if [ -t 1 ]; then
            progress_bar "$count" "$total" "${community:0:18}"
        fi

        if version=$(_test_community "$target" "$community"); then
            found=1
            [ -t 1 ] && printf '\n'
            printf '  %bVALID%b: %s (%s)\n' "$NEON_GREEN" "$NC" "$community" "$version"
            printf '%s (%s)\n' "$community" "$version" >> "$valid_file"
            command -v save_community >/dev/null 2>&1 && save_community "$community"
        fi
    done < "$wordlist"

    [ -t 1 ] && printf '\n'
    elapsed=$((SECONDS - start_time))
    echo "------------------------------------------------------------"
    if [ "$found" -eq 0 ]; then
        warning_msg "No valid community strings found (${total} tried in ${elapsed}s)"
        return 1
    fi
    success_msg "Found valid community strings!"
    info_msg "Results saved to: $valid_file"
    info_msg "Elapsed: ${elapsed}s"
    return 0
}

# Safe parallel brute-force. Wordlist entries are passed as positional
# arguments to worker invocations, never interpolated into shell code.
parallel_bruteforce() {
    local target=$1
    local wordlist=$2
    local threads=${3:-10}
    local valid_file
    local total start_time elapsed found_count line community

    if ! validate_ip "$target"; then
        error_msg "Invalid target IP: $target"
        return 1
    fi
    if ! validate_integer "$threads" 2 50; then
        error_msg "Threads must be between 2 and 50."
        return 1
    fi
    if [ ! -f "$wordlist" ] || [ ! -r "$wordlist" ]; then
        error_msg "Wordlist file not found or not readable: $wordlist"
        return 1
    fi
    if ! command -v xargs >/dev/null 2>&1; then
        error_msg "xargs is required for parallel mode."
        return 1
    fi

    draw_header "PARALLEL BRUTE-FORCE"
    info_msg "Target: $target | Workers: $threads | Timeout: ${SNMP_TIMEOUT}s"

    total=$(grep -cve '^[[:space:]]*$' "$wordlist" 2>/dev/null) || total=0
    if [ -z "$total" ] || [ "$total" -eq 0 ]; then
        error_msg "Wordlist is empty or invalid"
        return 1
    fi
    echo -e "  Wordlist: ${CYAN}$wordlist${NC} ($total non-empty entries)"
    echo "------------------------------------------------------------"

    umask 077
    mkdir -p "$_PROJECT_DIR/outputs"
    chmod 700 "$_PROJECT_DIR/outputs" 2>/dev/null || true
    valid_file="$_PROJECT_DIR/outputs/valid_communities_$(date +%s)_$$.txt"
    : > "$valid_file"
    chmod 600 "$valid_file"
    LAST_VALID_FILE="$valid_file"

    local worker_script="$_MODULE_DIR/bruteforcer.sh"
    start_time=$SECONDS
    # -d '\n': one community per line; -n 1: one line per worker call.
    # The line is appended as the final positional argument by xargs.
    xargs -r -d '\n' -P "$threads" -n 1 bash "$worker_script" --worker "$target" "$valid_file" < "$wordlist"
    elapsed=$((SECONDS - start_time))

    echo "------------------------------------------------------------"
    if [ -s "$valid_file" ]; then
        found_count=$(wc -l < "$valid_file")
        success_msg "Found $found_count valid community string(s)!"
        info_msg "Results saved to: $valid_file"
        while IFS= read -r line; do
            community="${line%% (*}"
            command -v save_community >/dev/null 2>&1 && save_community "$community"
        done < "$valid_file"
        info_msg "Elapsed: ${elapsed}s"
        return 0
    fi
    warning_msg "No valid community strings found (${total} tried in ${elapsed}s)"
    return 1
}

# Direct execution modes (sourced by snmp-strike.sh normally).
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    umask 077
    if [ "${1:-}" = "--worker" ]; then
        _worker_test_community "$2" "$3" "$4"
        exit $?
    fi
    if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
        echo "Usage: $0 <target_ip> [wordlist] [threads]"
        echo "       $0 --worker <target_ip> <result_file> <community>"
        exit 0
    fi
    if [ -z "${1:-}" ]; then
        echo "Usage: $0 <target_ip> [wordlist] [threads]" >&2
        exit 1
    fi
    brute_force_community "$1" "${2:-$_PROJECT_DIR/wordlists/common_communities.txt}" "${3:-1}"
fi
