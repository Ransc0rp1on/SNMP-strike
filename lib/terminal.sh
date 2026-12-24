#!/bin/bash
# lib/terminal.sh
# Authors: Ransc0rp1on & V3CTARUS
# Version: 2.0.0
# Terminal UI, colour handling, and hacker-style animations.

SNMP_STRIKE_VERSION="2.0.0"
SNMP_STRIKE_NO_ANIM="${SNMP_STRIKE_NO_ANIM:-0}"

# --- Colour handling ---------------------------------------------------------
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ] && [ "${SNMP_STRIKE_NO_COLOR:-0}" != "1" ] && [ "${TERM:-dumb}" != "dumb" ]; then
    _COLOR_ENABLED=1
    RED='\033[0;31m'
    GREEN='\033[0;32m'
    YELLOW='\033[1;33m'
    BLUE='\033[0;34m'
    CYAN='\033[0;36m'
    PURPLE='\033[0;35m'
    MAGENTA='\033[1;35m'
    BOLD='\033[1m'
    DIM='\033[2m'
    NEON_GREEN='\033[38;5;46m'
    NEON_CYAN='\033[38;5;51m'
    NEON_PURPLE='\033[38;5;141m'
    NEON_RED='\033[38;5;196m'
    NC='\033[0m'
else
    _COLOR_ENABLED=0
    RED=''; GREEN=''; YELLOW=''; BLUE=''; CYAN=''; PURPLE=''; MAGENTA=''
    BOLD=''; DIM=''; NEON_GREEN=''; NEON_CYAN=''; NEON_PURPLE=''; NEON_RED=''; NC=''
fi

# --- Internal helpers --------------------------------------------------------

# Animations only run in an interactive colour terminal.
animations_enabled() {
    [ "$SNMP_STRIKE_NO_ANIM" != "1" ] && [ "$_COLOR_ENABLED" -eq 1 ] && [ -t 1 ]
}

_term_width() {
    local cols
    cols=$(tput cols 2>/dev/null || echo 80)
    if ! [[ "$cols" =~ ^[0-9]+$ ]] || [ "$cols" -lt 40 ]; then
        cols=80
    elif [ "$cols" -gt 120 ]; then
        cols=120
    fi
    echo "$cols"
}

_repeat_char() {
    local char=$1 count=$2 out="" i
    if [ "$count" -lt 1 ]; then
        return 0
    fi
    for ((i = 0; i < count; i++)); do
        out+="$char"
    done
    printf '%s' "$out"
}

# Type a line character by character when animations are enabled.
type_line() {
    local text=$1
    local color=${2:-$GREEN}
    local delay=${3:-0.004}
    if animations_enabled; then
        printf "%b" "$color"
        local i
        for ((i = 0; i < ${#text}; i++)); do
            printf "%s" "${text:i:1}"
            sleep "$delay"
        done
        printf "%b\n" "$NC"
    else
        printf "%b%s%b\n" "$color" "$text" "$NC"
    fi
}

# --- Banner / boot simulation -------------------------------------------------

display_banner() {
    local user_name host_name now
    user_name="${USER:-operator}"
    host_name="$(hostname 2>/dev/null || echo localhost)"
    now="$(date '+%Y-%m-%d %H:%M:%S')"

    local -a art=(
'  ███████╗███╗   ██╗███╗   ███╗██████╗       ███████╗████████╗██████╗ ██╗██╗  ██╗███████╗'
'  ██╔════╝████╗  ██║████╗ ████║██╔══██╗      ██╔════╝╚══██╔══╝██╔══██╗██║██║ ██╔╝██╔════╝'
'  ███████╗██╔██╗ ██║██╔████╔██║██████╔╝█████╗███████╗   ██║   ██████╔╝██║█████╔╝ █████╗  '
'  ╚════██║██║╚██╗██║██║╚██╔╝██║██╔═══╝ ╚════╝╚════██║   ██║   ██╔══██╗██║██╔═██╗ ██╔══╝  '
'  ███████║██║ ╚████║██║ ╚═╝ ██║██║           ███████║   ██║   ██║  ██║██║██║  ██╗███████╗'
'  ╚══════╝╚═╝  ╚═══╝╚═╝     ╚═╝╚═╝           ╚══════╝   ╚═╝   ╚═╝  ╚═╝╚═╝╚═╝  ╚═╝╚══════╝'
    )
    local -a colors=("$NEON_GREEN" "$GREEN" "$NEON_CYAN" "$CYAN" "$NEON_PURPLE" "$PURPLE")

    if [ "$_COLOR_ENABLED" -eq 1 ]; then
        printf '\n'
        local i
        for i in "${!art[@]}"; do
            printf '%b%s%b\n' "${colors[$i]}" "${art[$i]}" "$NC"
        done
        printf '\n%b  ╭──────────────────────────────────────────────────────────────╮%b\n' "$DIM" "$NC"
        printf '%b  │%b %bSNMP Security Assessment Toolkit%b  %bv%s%b                   %b│%b\n' \
            "$DIM" "$NC" "$BOLD$NEON_GREEN" "$NC" "$DIM" "$SNMP_STRIKE_VERSION" "$NC" "$DIM" "$NC"
        printf '%b  │%b %buser%b %s@%s  %b•%b  %s                   %b│%b\n' \
            "$DIM" "$NC" "$NEON_CYAN" "$NC" "$user_name" "$host_name" "$DIM" "$NC" "$now" "$DIM" "$NC"
        printf '%b  ╰──────────────────────────────────────────────────────────────╯%b\n' "$DIM" "$NC"
        printf '  %bCredits:%b Ransc0rp1on %b&%b V3CTARUS  %b•%b  github.com/Ransc0rp1on/SNMP-strike\n\n' \
            "$BOLD" "$NC" "$DIM" "$NC" "$DIM" "$NC"
    else
        printf '\nSNMP-STRIKE v%s - SNMP Security Assessment Toolkit\n' "$SNMP_STRIKE_VERSION"
        printf 'Credits: Ransc0rp1on & V3CTARUS\n'
        printf 'github.com/Ransc0rp1on/SNMP-strike\n'
        printf '%s\n\n' "----------------------------------------------------------"
    fi
}

# Optional boot animation with a short matrix-style flicker.
boot_sequence() {
    if ! animations_enabled; then
        return 0
    fi

    printf '\033[2J\033[H'
    local frame line chars i j
    chars='0123456789abcdefABCDEF#$%&@*'
    for ((frame = 0; frame < 3; frame++)); do
        for ((line = 0; line < 6; line++)); do
            printf '%b' "$DIM$GREEN"
            for ((i = 0; i < 48; i++)); do
                j=$((RANDOM % ${#chars}))
                printf '%s' "${chars:j:1}"
            done
            printf '%b\n' "$NC"
        done
        sleep 0.05
        printf '\033[6A\033[J'
    done
    printf '\033[2J\033[H'

    display_banner
    type_line "  [boot] initializing snmp-strike core..." "$NEON_GREEN" 0.002
    type_line "  [boot] loading net-snmp interface..." "$NEON_CYAN" 0.002
    type_line "  [boot] arming community scanner..." "$NEON_GREEN" 0.002
    type_line "  [boot] terminal link ready." "$NEON_PURPLE" 0.002
    printf '\n'
}

# --- Spinner -----------------------------------------------------------------

_SPINNER_PID=""
_SPINNER_MSG=""

spinner_start() {
    _SPINNER_MSG="${1:-Working}"
    animations_enabled || return 0
    (
        local -a frames=('⠋' '⠙' '⠹' '⠸' '⠼' '⠴' '⠦' '⠧' '⠇' '⠏')
        local i=0
        while :; do
            printf '\r%b%s%b %b%s%b ' "${NEON_CYAN}" "${frames[$((i % 10))]}" "$NC" "$YELLOW" "$_SPINNER_MSG" "$NC"
            sleep 0.08
            i=$((i + 1))
        done
    ) &
    _SPINNER_PID=$!
}

spinner_stop() {
    if [ -n "${_SPINNER_PID:-}" ]; then
        kill "$_SPINNER_PID" 2>/dev/null || true
        wait "$_SPINNER_PID" 2>/dev/null || true
        _SPINNER_PID=""
        printf '\r\033[K'
    fi
}

# --- Menu / status ------------------------------------------------------------

display_status_bar() {
    local target="${TARGET:-}"
    local wordlist="${WORDLIST:-}"
    [ -n "$target" ] || target="not set"
    [ -n "$wordlist" ] || wordlist="default"
    wordlist="$(basename "$wordlist")"
    if [ "$_COLOR_ENABLED" -eq 1 ]; then
        printf '  %b┌─%b %bTARGET%b %b%s%b  %b│%b  %bWORDLIST%b %b%s%b\n' \
            "$DIM" "$NC" "$DIM" "$NC" "$NEON_CYAN" "$target" "$NC" \
            "$DIM" "$NC" "$DIM" "$NC" "$NEON_GREEN" "$wordlist" "$NC"
    else
        printf '  TARGET: %s | WORDLIST: %s\n' "$target" "$wordlist"
    fi
}

display_menu() {
    local width line
    width=$(_term_width)
    line="$(_repeat_char '─' $((width - 4)))"

    printf '\n'
    if [ "$_COLOR_ENABLED" -eq 1 ]; then
        printf '  %b╭%s╮%b\n' "$CYAN" "$line" "$NC"
        printf '  %b│%b %bMAIN MENU%b%*s%b│%b\n' "$CYAN" "$NC" "$BOLD$NEON_GREEN" "$NC" $((width - 16)) "" "$CYAN" "$NC"
        printf '  %b├%s┤%b\n' "$CYAN" "$line" "$NC"
    else
        printf 'MAIN MENU\n%s\n' "$line"
    fi

    printf '   %b[1]%b Target Configuration       %bset scope IP%b\n' "$NEON_GREEN" "$NC" "$DIM" "$NC"
    printf '   %b[2]%b Community String Scanner   %bdefault-list probe%b\n' "$NEON_GREEN" "$NC" "$DIM" "$NC"
    printf '   %b[3]%b Brute-force Community      %bwordlist attack%b\n' "$NEON_GREEN" "$NC" "$DIM" "$NC"
    printf '   %b[4]%b SNMP Enumeration           %bdump system OIDs%b\n' "$NEON_GREEN" "$NC" "$DIM" "$NC"
    printf '   %b[5]%b DoS Stress Test            %bauthorized targets only%b\n' "$NEON_RED" "$NC" "$DIM" "$NC"
    printf '   %b[6]%b Vulnerability Checks       %bdefaults / write / CVEs%b\n' "$NEON_GREEN" "$NC" "$DIM" "$NC"
    printf '   %b[7]%b Real-time Monitoring       %btcpdump + pcap analysis%b\n' "$NEON_GREEN" "$NC" "$DIM" "$NC"
    printf '   %b[8]%b Exit\n' "$NEON_PURPLE" "$NC"

    display_status_bar

    if [ "$_COLOR_ENABLED" -eq 1 ]; then
        printf '  %b╰%s╯%b\n' "$CYAN" "$line" "$NC"
        printf '  %broot%b=%s  %bversion%b=%s  %bno-anim%b=%s\n' \
            "$DIM" "$NC" "$([ "$(id -u)" -eq 0 ] && echo yes || echo no)" \
            "$DIM" "$NC" "$SNMP_STRIKE_VERSION" \
            "$DIM" "$NC" "$SNMP_STRIKE_NO_ANIM"
        printf '\n  %bsnmp-strike%b%b@%b%b%s%b %b»%b ' \
            "$NEON_GREEN" "$NC" "$DIM" "$NC" "$GREEN" "${USER:-operator}" "$NC" "$NEON_CYAN" "$NC"
    else
        printf '\nSelect option: '
    fi
}

# --- Messages -----------------------------------------------------------------

error_msg()   { printf '%b[-]%b %s\n' "$NEON_RED" "$NC" "$1" >&2; }
success_msg() { printf '%b[+]%b %s\n' "$NEON_GREEN" "$NC" "$1"; }
warning_msg() { printf '%b[!]%b %s\n' "$YELLOW" "$NC" "$1"; }
info_msg()    { printf '%b[*]%b %s\n' "$NEON_CYAN" "$NC" "$1"; }
debug_msg() {
    if [ "${DEBUG:-false}" = "true" ]; then
        printf '%b[DEBUG]%b %s\n' "$PURPLE" "$NC" "$1"
    fi
}

# --- Progress / charts / headers ---------------------------------------------

# progress_bar current total [label]
progress_bar() {
    local current_step=${1:-0}
    local total_steps=${2:-1}
    local label=${3:-}
    local width cols filled empty pct

    if [ "$total_steps" -le 0 ]; then
        total_steps=1
    fi
    if [ "$current_step" -gt "$total_steps" ]; then
        current_step=$total_steps
    fi
    pct=$((current_step * 100 / total_steps))

    # Avoid noisy repeated lines when output is not a terminal.
    if [ ! -t 1 ]; then
        if [ "$current_step" -eq "$total_steps" ]; then
            printf '[%d/%d] %s\n' "$current_step" "$total_steps" "$label"
        fi
        return 0
    fi

    cols=$(_term_width)
    width=$((cols - 28 - ${#label}))
    [ "$width" -lt 10 ] && width=10
    filled=$((current_step * width / total_steps))
    empty=$((width - filled))

    printf '\r  '
    [ -n "$label" ] && printf '%b%s%b ' "$BOLD" "$label" "$NC"
    printf '%b%s%b%b%s%b %3d%% ' \
        "$NEON_GREEN" "$(_repeat_char '█' "$filled")" "$NC" \
        "$DIM" "$(_repeat_char '░' "$empty")" "$NC" "$pct"
    if [ "$current_step" -eq "$total_steps" ]; then
        printf '\n'
    fi
}

# draw_bar_chart value max label
draw_bar_chart() {
    local value=${1:-0}
    local max=${2:-100}
    local label=${3:-Value}
    local width=50 percentage bars spaces

    if [ "$max" -le 0 ]; then
        percentage=0
    else
        percentage=$((value * 100 / max))
    fi
    if [ "$percentage" -lt 0 ]; then percentage=0; fi
    if [ "$percentage" -gt 100 ]; then percentage=100; fi

    bars=$((percentage * width / 100))
    spaces=$((width - bars))
    printf '  %b%-15s%b %b[%s%s]%b %3d%%\n' \
        "$CYAN" "$label" "$NC" "$NEON_GREEN" \
        "$(_repeat_char '█' "$bars")" "$(_repeat_char '░' "$spaces")" "$NC" "$percentage"
}

# draw_header title
draw_header() {
    local title=$1
    local width inner pad_line title_len padding
    width=$(_term_width)
    inner=$((width - 6))
    title_len=${#title}
    padding=$(((inner - title_len - 2) / 2))
    [ "$padding" -lt 1 ] && padding=1
    pad_line="$(_repeat_char '═' $((padding - 1)))"
    local right=$((inner - title_len - 2 - padding + 1))
    [ "$right" -lt 0 ] && right=0

    printf '\n%b  ╔%s╗%b\n' "$NEON_CYAN" "$(_repeat_char '═' "$inner")" "$NC"
    printf '%b  ║%s %b%s%b %s%b║%b\n' "$NEON_CYAN" "$pad_line" "$BOLD$NEON_GREEN" "$title" "$NC" "$(_repeat_char '═' "$right")" "$NEON_CYAN" "$NC"
    printf '%b  ╚%s╝%b\n' "$NEON_CYAN" "$(_repeat_char '═' "$inner")" "$NC"
}

# confirm_action message
confirm_action() {
    local message=$1 choice
    printf '%b[?]%b %s (y/n): ' "$YELLOW" "$NC" "$message"
    if ! read -r choice; then
        return 1
    fi
    [[ "$choice" =~ ^[yY]$ ]]
}
