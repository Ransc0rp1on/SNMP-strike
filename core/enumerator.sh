#!/bin/bash
# core/enumerator.sh
# Authors: Ransc0rp1on & V3CTARUS

# Resolve this script's location so library paths work whether this file is
# sourced from snmp-strike.sh or executed directly.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
source "$SCRIPT_DIR/../lib/terminal.sh"

# Function to enumerate SNMP
enumerate_snmp() {
    local target=$1
    local community=$2
    local version=$3
    mkdir -p "$PROJECT_DIR/outputs"
    local output_file="$PROJECT_DIR/outputs/enum_${target}_$(date +%s).txt"
    
    draw_header "SNMP ENUMERATION"
    info_msg "Target: $target | Community: $community"
    info_msg "Output: $output_file"
    
    # Common MIBs to query. We use numeric base OIDs so enumeration works even
    # when MIB definition files are not installed. Format: "label|oid".
    local mibs=(
        "system|1.3.6.1.2.1.1"             # System info
        "interfaces|1.3.6.1.2.1.2"         # Network interfaces
        "at|1.3.6.1.2.1.3"                 # Legacy ARP table
        "ip|1.3.6.1.2.1.4"                 # IP info
        "ipNetToMedia|1.3.6.1.2.1.4.22"    # IP to MAC mapping (ARP)
        "icmp|1.3.6.1.2.1.5"               # ICMP stats
        "tcp|1.3.6.1.2.1.6"                # TCP connections
        "udp|1.3.6.1.2.1.7"                # UDP endpoints
        "snmp|1.3.6.1.2.1.11"              # SNMP stats
        "hrStorage|1.3.6.1.2.1.25.2"       # Storage info
        "hrSWRun|1.3.6.1.2.1.25.4"         # Running processes
        "hrSWInstalled|1.3.6.1.2.1.25.6"   # Installed software
        "dot1dBridge|1.3.6.1.2.1.17"       # Bridge info
        "lldp|1.0.8802.1.1.2"              # LLDP neighbors
    )
    
    # Start enumeration
    echo "SNMP Enumeration Report" > "$output_file"
    echo "Target: $target" >> "$output_file"
    echo "Community: $community" >> "$output_file"
    echo "Version: $version" >> "$output_file"
    echo "Started: $(date)" >> "$output_file"
    echo "==========================================" >> "$output_file"
    
    for entry in "${mibs[@]}"; do
        local label="${entry%%|*}"
        local oid="${entry##*|}"
        echo -e "\n${BLUE}[+] Enumerating $label${NC}"
        echo -e "\n===== $label ($oid) =====" >> "$output_file"
        
        local data
        data=$(timeout 5 snmpwalk -v "$version" -c "$community" "$target" "$oid" 2>/dev/null)
        
        # Check if we got any results
        if [ -n "$data" ]; then
            echo "$data" >> "$output_file"
            echo "  Retrieved $(echo "$data" | wc -l) entries" | tee -a "$output_file"
        else
            echo "  No data found for $label" | tee -a "$output_file"
        fi
    done
    
    # Try to extract specific useful info
    echo -e "\n${BLUE}[+] Extracting key information${NC}"
    extract_key_info "$output_file" "$target" "$community" "$version"
    
    echo "==========================================" >> "$output_file"
    echo "Completed: $(date)" >> "$output_file"
    
    success_msg "Enumeration completed"
    info_msg "Full report saved to: $output_file"
}

# Function to extract key information using direct numeric-OID queries so the
# summary works regardless of whether MIB definition files are installed.
# Arguments: file, target, community, version
extract_key_info() {
    local file=$1
    local target=$2
    local community=$3
    local version=$4
    mkdir -p "$PROJECT_DIR/outputs"
    local summary="$PROJECT_DIR/outputs/summary_$(date +%s).txt"

    local section label oid

    # System info (scalar values)
    section="SYSTEM INFORMATION"
    {
        echo ""
        echo "=== $section ==="
        for entry in "sysDescr|1.3.6.1.2.1.1.1.0" "sysUpTime|1.3.6.1.2.1.1.3.0" \
                    "sysContact|1.3.6.1.2.1.1.4.0" "sysName|1.3.6.1.2.1.1.5.0" \
                    "sysLocation|1.3.6.1.2.1.1.6.0"; do
            label="${entry%%|*}"; oid="${entry##*|}"
            echo "$(snmpget -v "$version" -c "$community" "$target" "$oid" 2>/dev/null)"
        done
    } | tee "$summary"

    # Network interfaces
    section="NETWORK INTERFACES"
    echo -e "\n${YELLOW}=== $section ===${NC}" | tee -a "$summary"
    snmpwalk -v "$version" -c "$community" "$target" .1.3.6.1.2.1.2.2.1.2 2>/dev/null | tee -a "$summary"

    # ARP table
    section="ARP TABLE"
    echo -e "\n${YELLOW}=== $section ===${NC}" | tee -a "$summary"
    snmpwalk -v "$version" -c "$community" "$target" .1.3.6.1.2.1.4.22.1.2 2>/dev/null | tee -a "$summary"

    # Running processes
    section="RUNNING PROCESSES"
    echo -e "\n${YELLOW}=== $section ===${NC}" | tee -a "$summary"
    snmpwalk -v "$version" -c "$community" "$target" .1.3.6.1.2.1.25.4.2.1.2 2>/dev/null | tee -a "$summary"

    # Installed software
    section="INSTALLED SOFTWARE"
    echo -e "\n${YELLOW}=== $section ===${NC}" | tee -a "$summary"
    snmpwalk -v "$version" -c "$community" "$target" .1.3.6.1.2.1.25.6.3.1.2 2>/dev/null | tee -a "$summary"

    # Storage info
    section="STORAGE INFORMATION"
    echo -e "\n${YELLOW}=== $section ===${NC}" | tee -a "$summary"
    snmpwalk -v "$version" -c "$community" "$target" .1.3.6.1.2.1.25.2.3.1.3 2>/dev/null | tee -a "$summary"

    info_msg "Summary saved to: $summary"
}

# Function to test write access
test_write_access() {
    local target=$1
    local community=$2
    local version=$3
    
    draw_header "WRITE ACCESS TEST"
    info_msg "Target: $target | Community: $community"
    
    # snmpEnableAuthenTraps.0 is a writable scalar present on every standard
    # net-snmp agent. (sysContact.0 was used before, but it is read-only on
    # many hardened Debian/Kali builds, which caused false negatives.)
    local oid=".1.3.6.1.2.1.11.30.0"
    
    echo -e "\n${BLUE}[+] Testing write access${NC}"
    echo "  Using OID: snmpEnableAuthenTraps.0 ($oid)"
    
    # Capture the original value so we can restore it afterwards.
    local original
    original=$(snmpget -Oqv -v "$version" -c "$community" "$target" "$oid" 2>/dev/null | grep -oE '[0-9]+' | tail -1)
    original=${original:-1}
    
    # Toggle to a value different from the original (1=enabled, 2=disabled).
    local test_value=1
    [ "$original" = "1" ] && test_value=2
    
    if snmpset -v "$version" -c "$community" "$target" "$oid" i "$test_value" >/dev/null 2>&1; then
        # Verify the change took effect
        local result
        result=$(snmpget -Oqv -v "$version" -c "$community" "$target" "$oid" 2>/dev/null | grep -oE '[0-9]+' | tail -1)
        
        if [ "$result" = "$test_value" ]; then
            warning_msg "WRITE ACCESS CONFIRMED!"
            echo "  System is vulnerable to configuration changes"
            # Restore the original value (non-destructive test)
            snmpset -v "$version" -c "$community" "$target" "$oid" i "$original" >/dev/null 2>&1
            return 0
        fi
    fi
    
    success_msg "No write access detected"
    return 1
}