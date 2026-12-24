#!/bin/bash
# snmp-strike.sh
# Authors: Ransc0rp1on & V3CTARUS
# Version: 2.0.0
# Last Updated: 2026-12-25

DEBUG="${DEBUG:-false}"
SNMP_STRIKE_VERSION="2.0.0"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SNMP_STRIKE_ROOT="$SCRIPT_DIR"
cd "$SNMP_STRIKE_ROOT" || exit 1

usage() {
    cat <<USAGE
SNMP-strike v${SNMP_STRIKE_VERSION} - SNMP Security Assessment Toolkit

Usage:
  sudo ./snmp-strike.sh [options]

Options:
  --no-anim      Disable boot animation and terminal effects
  --no-color     Disable ANSI colors
  --version      Show version and exit
  -h, --help     Show this help and exit

Environment:
  DEBUG=true             Enable debug messages
  SNMP_STRIKE_NO_ANIM=1  Disable animations (same as --no-anim)
  SNMP_STRIKE_NO_COLOR=1 Disable colors (same as --no-color)
  SNMP_TIMEOUT=2         Per-attempt SNMP timeout in seconds (1-30)

Use only against systems you own or have explicit written authorization to test.
USAGE
}

# Parse command line arguments before loading color-aware libraries.
for arg in "$@"; do
    case "$arg" in
        --no-anim)
            SNMP_STRIKE_NO_ANIM=1
            ;;
        --no-color)
            SNMP_STRIKE_NO_COLOR=1
            ;;
        --version|-v)
            echo "SNMP-strike ${SNMP_STRIKE_VERSION}"
            exit 0
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Unknown option: $arg" >&2
            echo "Run '$0 --help' for usage." >&2
            exit 1
            ;;
    esac
done

export SNMP_STRIKE_NO_ANIM="${SNMP_STRIKE_NO_ANIM:-0}"
export SNMP_STRIKE_NO_COLOR="${SNMP_STRIKE_NO_COLOR:-0}"

# Load libraries from the 'lib' directory
source "$SNMP_STRIKE_ROOT/lib/terminal.sh"
source "$SNMP_STRIKE_ROOT/lib/network.sh"

# Configuration
TARGET=""
INTERFACE=$(get_default_interface) || INTERFACE="eth0"
WORDLIST="wordlists/common_communities.txt"
DEFAULT_WORDLIST="wordlists/common_communities.txt"
VALID_COMMUNITIES=()
SELECTED_COMMUNITY=""
ATTACK_PID=""
TCPDUMP_PID=""
TERMINAL_PID=""
ATTACK_RUNNING=false

check_dependencies() {
    local missing=()
    local tools=("snmpwalk" "snmpget" "snmpset" "snmpbulkwalk" "tcpdump" "ping" "timeout" "nmap" "ip" "xargs")
    local tool
    for tool in "${tools[@]}"; do
        if ! command -v "$tool" &>/dev/null; then
            missing+=("$tool")
        fi
    done
    if [ ${#missing[@]} -gt 0 ]; then
        error_msg "Missing dependencies: ${missing[*]}"
        warning_msg "Please run ./install.sh to install missing packages."
        return 1
    fi
    success_msg "All required dependencies are installed."
    return 0
}

# Save a valid community string to the in-memory array.
save_community() {
    local comm=$1 c exists=0
    for c in "${VALID_COMMUNITIES[@]}"; do
        if [[ "$c" == "$comm" ]]; then
            exists=1
            break
        fi
    done
    if [ "$exists" -eq 0 ]; then
        VALID_COMMUNITIES+=("$comm")
        debug_msg "Saved community: $comm"
    fi
}

# Clean up only processes started by this tool.
cleanup() {
    trap - EXIT INT TERM
    debug_msg "Cleaning up..."
    spinner_stop 2>/dev/null || true
    if declare -F stop_attack >/dev/null 2>&1; then
        stop_attack
    fi
    if [ -n "${ATTACK_PID:-}" ]; then
        kill -TERM -- "-$ATTACK_PID" 2>/dev/null || true
        kill -TERM "$ATTACK_PID" 2>/dev/null || true
        debug_msg "Killed attack process (PID: $ATTACK_PID)."
    fi
    if [ -n "${TCPDUMP_PID:-}" ]; then
        kill -INT "$TCPDUMP_PID" 2>/dev/null || true
        debug_msg "Killed tcpdump process (PID: $TCPDUMP_PID)."
    fi
    if [ -n "${TERMINAL_PID:-}" ]; then
        kill -TERM "$TERMINAL_PID" 2>/dev/null || true
        debug_msg "Killed terminal process (PID: $TERMINAL_PID)."
    fi
    exit 0
}

# Prompt user to choose a community string from VALID_COMMUNITIES or manual input.
select_community_string() {
    local input community i idx
    SELECTED_COMMUNITY=""
    if [ ${#VALID_COMMUNITIES[@]} -gt 0 ]; then
        echo "Select community string:"
        for i in "${!VALID_COMMUNITIES[@]}"; do
            printf '  [%d] %s\n' "$((i + 1))" "${VALID_COMMUNITIES[$i]}"
        done
        printf 'Enter index or community string: '
        read -r input || return 1
        if [[ "$input" =~ ^[0-9]+$ ]]; then
            idx=$((10#$input))
            if [ "$idx" -ge 1 ] && [ "$idx" -le ${#VALID_COMMUNITIES[@]} ]; then
                community="${VALID_COMMUNITIES[$((idx - 1))]}"
            else
                error_msg "Invalid community index."
                return 1
            fi
        else
            community="$input"
        fi
    else
        printf 'Enter SNMP community string: '
        read -r community || return 1
    fi
    if ! validate_community_string "$community"; then
        error_msg "Invalid community string (empty, too long, or contains control characters)."
        return 1
    fi
    SELECTED_COMMUNITY="$community"
    return 0
}

main() {
    if animations_enabled; then
        boot_sequence
    else
        display_banner
    fi

    info_msg "Use only against systems you own or have explicit written authorization to test."
    echo

    if [ "$(id -u)" -ne 0 ]; then
        warning_msg "Not running as root. Features like traffic capture,"
        warning_msg "real-time monitoring, and UDP port scanning may fail."
        warning_msg "Tip: run with 'sudo ./snmp-strike.sh'."
        echo
    fi

    check_dependencies || exit 1

    umask 077
    mkdir -p outputs
    chmod 700 outputs 2>/dev/null || true

    while true; do
        display_menu
        if ! read -r choice; then
            echo
            break
        fi

        case "$choice" in
            1)
                echo -n "Enter target IP: "
                if ! read -r TARGET; then
                    TARGET=""
                    break
                fi
                if ! validate_ip "$TARGET"; then
                    error_msg "Invalid IP address format."
                    TARGET=""
                    continue
                fi
                if ! is_alive "$TARGET"; then
                    warning_msg "Target not responding to ping."
                    if ! confirm_action "Continue anyway?"; then
                        TARGET=""
                        continue
                    fi
                fi
                if ! is_snmp_open "$TARGET"; then
                    warning_msg "SNMP port (161/udp) appears closed."
                    if ! confirm_action "Continue anyway?"; then
                        TARGET=""
                        continue
                    fi
                fi
                success_msg "Target set to $TARGET."
                ;;
            2)
                if [ -z "$TARGET" ]; then
                    error_msg "No target configured!"
                else
                    source "$SNMP_STRIKE_ROOT/core/scanner.sh"
                    scan_community_strings "$TARGET"
                fi
                ;;
            3)
                if [ -z "$TARGET" ]; then
                    error_msg "No target configured!"
                else
                    source "$SNMP_STRIKE_ROOT/core/bruteforcer.sh"
                    if choose_wordlist "$SNMP_STRIKE_ROOT"; then
                        WORDLIST="$SELECTED_WORDLIST"
                        echo -n "Concurrent workers [1-50, default: 1]: "
                        read -r workers || workers="1"
                        workers="${workers:-1}"
                        if ! validate_integer "$workers" 1 50; then
                            error_msg "Workers must be an integer between 1 and 50."
                            continue
                        fi
                        brute_force_community "$TARGET" "$WORDLIST" "$workers"
                    else
                        info_msg "Wordlist selection cancelled."
                    fi
                fi
                ;;
            4)
                if [ -z "$TARGET" ]; then
                    error_msg "No target configured!"
                else
                    source "$SNMP_STRIKE_ROOT/core/enumerator.sh"
                    if select_community_string; then
                        printf 'SNMP version (1|2c) [default: 2c]: '
                        read -r version || version="2c"
                        version="${version:-2c}"
                        if [[ ! "$version" =~ ^(1|2c)$ ]]; then
                            error_msg "Invalid SNMP version. Use 1 or 2c."
                            continue
                        fi
                        enumerate_snmp "$TARGET" "$SELECTED_COMMUNITY" "$version"
                    fi
                fi
                ;;
            5)
                if [ -z "$TARGET" ]; then
                    error_msg "No target configured!"
                else
                    source "$SNMP_STRIKE_ROOT/core/attack_engine.sh"
                    if select_community_string; then
                        run_dos_attack "$TARGET" "$SELECTED_COMMUNITY"
                    fi
                fi
                ;;
            6)
                if [ -z "$TARGET" ]; then
                    error_msg "No target configured!"
                else
                    source "$SNMP_STRIKE_ROOT/core/vulnerability.sh"
                    if select_community_string; then
                        printf 'SNMP version (1|2c) [default: 2c]: '
                        read -r version || version="2c"
                        version="${version:-2c}"
                        if [[ "$version" =~ ^(1|2c)$ ]]; then
                            check_snmp_vulnerabilities "$TARGET" "$SELECTED_COMMUNITY" "$version"
                        else
                            error_msg "Invalid SNMP version. Use 1 or 2c."
                        fi
                    fi
                fi
                ;;
            7)
                if [ -z "$TARGET" ]; then
                    error_msg "No target configured!"
                else
                    source "$SNMP_STRIKE_ROOT/core/monitor.sh"
                    printf 'Network interface [default: %s]: ' "$INTERFACE"
                    read -r custom_interface || custom_interface=""
                    local interface="${custom_interface:-$INTERFACE}"
                    printf 'Load capture file? (y/n) [default: n]: '
                    read -r load_choice || load_choice="n"
                    if [ "$load_choice" = "y" ] || [ "$load_choice" = "Y" ]; then
                        printf 'Enter capture file path: '
                        read -r capture_file || capture_file=""
                        analyze_capture "$capture_file"
                    else
                        monitor_traffic "$interface"
                    fi
                fi
                ;;
            8)
                info_msg "Exiting..."
                exit 0
                ;;
            *)
                error_msg "Invalid option!"
                ;;
        esac

        printf '\nPress Enter to continue...'
        read -r _ || break
    done
}

trap cleanup SIGINT SIGTERM EXIT
main "$@"
