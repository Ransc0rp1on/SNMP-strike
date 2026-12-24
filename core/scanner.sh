#!/bin/bash
# core/scanner.sh
# Author: Ransc0rp1on
# Version: 2.0.0

_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_PROJECT_DIR="$(cd "$_MODULE_DIR/.." && pwd)"
source "$_MODULE_DIR/../lib/terminal.sh"
source "$_MODULE_DIR/../lib/network.sh"
source "$_MODULE_DIR/bruteforcer.sh"

scan_community_strings() {
    local target=$1
    local wordlist="$_PROJECT_DIR/wordlists/common_communities.txt"
    local vulnerable=0
    local -a found_strings=()
    local -a default_strings=()
    local string version count=0 total

    if ! validate_ip "$target"; then
        error_msg "Invalid target IP: $target"
        return 2
    fi

    draw_header "SNMP COMMUNITY SCANNER"
    info_msg "Target: $target"
    echo -e "\n${BLUE}[+] Checking if SNMP service is running...${NC}"

    if ! check_host_alive "$target"; then
        error_msg "Target $target is not reachable!"
        return 2
    fi

    if ! check_snmp_service "$target"; then
        warning_msg "SNMP service may not be running or is filtered"
        echo -e "  ${YELLOW}Note:${NC} SNMP uses UDP port 161, which may not show in regular TCP scans"
        if ! confirm_action "Continue with community string testing anyway?"; then
            return 2
        fi
    fi

    # Use the bundled common wordlist when available, fall back to built-ins.
    if [ -f "$wordlist" ] && [ -r "$wordlist" ]; then
        mapfile -t default_strings < <(sed '/^[[:space:]]*$/d' "$wordlist" | tr -d '\r')
    else
        default_strings=("public" "private" "manager" "admin" "snmp" "cisco" "read" "write" "monitor" "guest")
    fi
    total=${#default_strings[@]}
    if [ "$total" -eq 0 ]; then
        error_msg "No community strings available to test."
        return 2
    fi

    echo -e "\n${BLUE}[+] Scanning ${total} common community strings${NC}"
    for string in "${default_strings[@]}"; do
        ((count++)) || true
        validate_community_string "$string" || continue
        if [ -t 1 ]; then
            progress_bar "$count" "$total" "${string:0:18}"
        fi
        if version=$(_test_community "$target" "$string"); then
            [ -t 1 ] && printf '\n'
            echo -e "  ${NEON_RED}VULNERABLE${NC}: Found community string '${string}' ($version)"
            vulnerable=1
            found_strings+=("$string ($version)")
            command -v save_community >/dev/null 2>&1 && save_community "$string"
        fi
    done
    [ -t 1 ] && printf '\n'

    echo -e "\n--------------------------------------------"
    if [ ${#found_strings[@]} -gt 0 ]; then
        echo -e "${YELLOW}[+] Found community strings:${NC}"
        for str in "${found_strings[@]}"; do
            echo "  - $str"
        done
    else
        echo -e "${YELLOW}[!] No community strings found with default list${NC}"
    fi

    if [ "$vulnerable" -eq 1 ]; then
        warning_msg "Default/common community strings found!"
        echo "    This system may be exposed to information disclosure and configuration changes."
        echo "    Remediation: replace default strings, restrict UDP/161, and migrate to SNMPv3."
        info_msg "Try option 4 (enumeration) or option 6 (vulnerability checks) for validation."
        return 0
    fi

    info_msg "No community strings found with the common list"
    info_msg "Try option 3 to brute-force with a larger wordlist"
    return 2
}

# Function to check if host is alive
check_host_alive() {
    is_alive "$1"
}

# Function to check if SNMP service is running
check_snmp_service() {
    local target=$1

    if command -v nmap >/dev/null 2>&1 && [ "$(id -u)" -eq 0 ]; then
        if nmap -sU -p 161 -Pn --host-timeout 10s "$target" 2>/dev/null | grep -q "161/udp[[:space:]]*open"; then
            return 0
        fi
    fi

    if timeout 2 snmpget -v2c -t 1 -r 0 -c public "$target" .1.3.6.1.2.1.1.1.0 >/dev/null 2>&1; then
        return 0
    fi
    return 1
}
