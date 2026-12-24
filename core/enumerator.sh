#!/bin/bash
# core/enumerator.sh
# Authors: Ransc0rp1on & V3CTARUS
# Version: 2.0.0

_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_PROJECT_DIR="$(cd "$_MODULE_DIR/.." && pwd)"
source "$_MODULE_DIR/../lib/terminal.sh"
source "$_MODULE_DIR/../lib/network.sh"

# Function to enumerate SNMP
enumerate_snmp() {
    local target=$1
    local community=$2
    local version=$3
    local output_file entry label oid data

    if ! validate_ip "$target"; then
        error_msg "Invalid target IP: $target"
        return 1
    fi
    if ! validate_community_string "$community"; then
        error_msg "Invalid community string."
        return 1
    fi
    if [[ ! "$version" =~ ^(1|2c)$ ]]; then
        error_msg "Unsupported SNMP version for enumeration: $version (use 1 or 2c)"
        return 1
    fi

    umask 077
    mkdir -p "$_PROJECT_DIR/outputs"
    chmod 700 "$_PROJECT_DIR/outputs" 2>/dev/null || true
    output_file="$_PROJECT_DIR/outputs/enum_${target}_$(date +%s)_$$.txt"
    : > "$output_file"
    chmod 600 "$output_file"

    draw_header "SNMP ENUMERATION"
    info_msg "Target: $target | Community: $community | Version: $version"
    info_msg "Output: $output_file"

    # Numeric base OIDs so enumeration works without MIB definition files.
    local mibs=(
        "system|1.3.6.1.2.1.1"
        "interfaces|1.3.6.1.2.1.2"
        "at|1.3.6.1.2.1.3"
        "ip|1.3.6.1.2.1.4"
        "ipNetToMedia|1.3.6.1.2.1.4.22"
        "icmp|1.3.6.1.2.1.5"
        "tcp|1.3.6.1.2.1.6"
        "udp|1.3.6.1.2.1.7"
        "snmp|1.3.6.1.2.1.11"
        "hrStorage|1.3.6.1.2.1.25.2"
        "hrSWRun|1.3.6.1.2.1.25.4"
        "hrSWInstalled|1.3.6.1.2.1.25.6"
        "dot1dBridge|1.3.6.1.2.1.17"
        "lldp|1.0.8802.1.1.2"
    )

    {
        echo "SNMP Enumeration Report"
        echo "Target: $target"
        echo "Community: $community"
        echo "Version: $version"
        echo "Started: $(date)"
        echo "=========================================="
    } > "$output_file"

    local idx=0 total=${#mibs[@]}
    for entry in "${mibs[@]}"; do
        idx=$((idx + 1))
        label="${entry%%|*}"
        oid="${entry##*|}"
        if [ -t 1 ]; then
            progress_bar "$idx" "$total" "${label:0:18}"
        fi
        echo -e "\n${BLUE}[+] Enumerating $label${NC}"
        printf '\n===== %s (%s) =====\n' "$label" "$oid" >> "$output_file"

        data=$(timeout 5 snmpwalk -v "$version" -t 2 -r 1 -c "$community" "$target" "$oid" 2>/dev/null) || true
        if [ -n "$data" ]; then
            printf '%s\n' "$data" >> "$output_file"
            echo "  Retrieved $(printf '%s\n' "$data" | wc -l) entries" | tee -a "$output_file"
        else
            echo "  No data found for $label" | tee -a "$output_file"
        fi
    done
    [ -t 1 ] && printf '\n'

    echo -e "\n${BLUE}[+] Extracting key information${NC}"
    extract_key_info "$output_file" "$target" "$community" "$version"

    {
        echo "=========================================="
        echo "Completed: $(date)"
    } >> "$output_file"

    success_msg "Enumeration completed"
    info_msg "Full report saved to: $output_file"
}

# Extract key info via direct numeric-OID queries (works without MIB files).
extract_key_info() {
    local file=$1
    local target=$2
    local community=$3
    local version=$4
    local summary label oid entry

    umask 077
    mkdir -p "$_PROJECT_DIR/outputs"
    summary="$_PROJECT_DIR/outputs/summary_${target}_$(date +%s)_$$.txt"
    : > "$summary"
    chmod 600 "$summary"

    {
        echo "=== SYSTEM INFORMATION ==="
        for entry in "sysDescr|1.3.6.1.2.1.1.1.0" "sysUpTime|1.3.6.1.2.1.1.3.0" \
                    "sysContact|1.3.6.1.2.1.1.4.0" "sysName|1.3.6.1.2.1.1.5.0" \
                    "sysLocation|1.3.6.1.2.1.1.6.0"; do
            label="${entry%%|*}"; oid="${entry##*|}"
            printf '%s: ' "$label"
            snmpget -v "$version" -t 2 -r 1 -c "$community" "$target" "$oid" 2>/dev/null || true
        done
    } | tee "$summary"

    echo -e "\n${YELLOW}=== NETWORK INTERFACES ===${NC}" | tee -a "$summary"
    snmpwalk -v "$version" -t 2 -r 1 -c "$community" "$target" .1.3.6.1.2.1.2.2.1.2 2>/dev/null | tee -a "$summary" || true

    echo -e "\n${YELLOW}=== ARP TABLE ===${NC}" | tee -a "$summary"
    snmpwalk -v "$version" -t 2 -r 1 -c "$community" "$target" .1.3.6.1.2.1.4.22.1.2 2>/dev/null | tee -a "$summary" || true

    echo -e "\n${YELLOW}=== RUNNING PROCESSES ===${NC}" | tee -a "$summary"
    snmpwalk -v "$version" -t 2 -r 1 -c "$community" "$target" .1.3.6.1.2.1.25.4.2.1.2 2>/dev/null | tee -a "$summary" || true

    echo -e "\n${YELLOW}=== INSTALLED SOFTWARE ===${NC}" | tee -a "$summary"
    snmpwalk -v "$version" -t 2 -r 1 -c "$community" "$target" .1.3.6.1.2.1.25.6.3.1.2 2>/dev/null | tee -a "$summary" || true

    echo -e "\n${YELLOW}=== STORAGE INFORMATION ===${NC}" | tee -a "$summary"
    snmpwalk -v "$version" -t 2 -r 1 -c "$community" "$target" .1.3.6.1.2.1.25.2.3.1.3 2>/dev/null | tee -a "$summary" || true

    info_msg "Summary saved to: $summary"
}

# Test write access using a reversible toggle of snmpEnableAuthenTraps.0.
test_write_access() {
    local target=$1
    local community=$2
    local version=$3
    local oid=".1.3.6.1.2.1.11.30.0"
    local original test_value result

    if ! validate_ip "$target"; then
        error_msg "Invalid target IP: $target"
        return 1
    fi
    if ! validate_community_string "$community"; then
        error_msg "Invalid community string."
        return 1
    fi
    if [[ ! "$version" =~ ^(1|2c)$ ]]; then
        error_msg "Unsupported SNMP version: $version"
        return 1
    fi

    draw_header "WRITE ACCESS TEST"
    info_msg "Target: $target | Community: $community"
    echo -e "\n${BLUE}[+] Testing write access${NC}"
    echo "  Using OID: snmpEnableAuthenTraps.0 ($oid)"

    if ! confirm_action "This performs a temporary reversible snmpset. Continue?"; then
        info_msg "Write access test cancelled."
        return 1
    fi

    original=$(snmpget -Oqv -v "$version" -t 2 -r 1 -c "$community" "$target" "$oid" 2>/dev/null | grep -oE '[0-9]+' | tail -1)
    if [ -z "$original" ]; then
        warning_msg "Unable to read current value; skipping write test to avoid unintended changes."
        return 1
    fi

    test_value=1
    [ "$original" = "1" ] && test_value=2

    if snmpset -v "$version" -t 2 -r 1 -c "$community" "$target" "$oid" i "$test_value" >/dev/null 2>&1; then
        result=$(snmpget -Oqv -v "$version" -t 2 -r 1 -c "$community" "$target" "$oid" 2>/dev/null | grep -oE '[0-9]+' | tail -1)
        # Restore the original value regardless of verification outcome.
        if ! snmpset -v "$version" -t 2 -r 1 -c "$community" "$target" "$oid" i "$original" >/dev/null 2>&1; then
            error_msg "Failed to restore snmpEnableAuthenTraps.0 to original value ($original)!"
            echo "  Manual remediation required: set $oid to $original"
        fi
        if [ "$result" = "$test_value" ]; then
            warning_msg "WRITE ACCESS CONFIRMED!"
            echo "  System allows configuration changes with this community string"
            echo "  Original value restored: $original"
            return 0
        fi
    fi

    success_msg "No write access detected"
    return 1
}
