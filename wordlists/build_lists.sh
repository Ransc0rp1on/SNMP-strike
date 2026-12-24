#!/usr/bin/env bash
# Rebuild generated and merged SNMP community wordlists.
# Usage: ./wordlists/build_lists.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

BASES=(
    public private admin administrator root user guest test demo temp snmp snmpd
    manager network security monitor read write readonly readwrite cisco router
    switch default password secret server system backup ops noc it support service
    operator sysadmin netadmin mgmt manage control automation scada plc iot corp
    office home lab dev prod internal external local localhost community ro rw
    publicro privatero adminro managerro monitorro snmpuser snmpadmin
    snmpcommunity mycommunity vpn dmz wifi printer camera linux windows ubuntu
    oracle sap mail web dns ldap domain
)
SUFFIXES=("" 1 12 123 1234 12345 2023 2024 2025 2026 "!" "@" "#" _ro -ro _rw -rw _read -read _write -write admin pass password 01 001)

TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT

for base in "${BASES[@]}"; do
    for suffix in "${SUFFIXES[@]}"; do
        printf '%s%s\n' "$base" "$suffix"
    done
done > "$TMP"

for base in public private admin snmp manager monitor cisco; do
    printf '%s\n' "${base^}" "${base^^}"
done >> "$TMP"

LC_ALL=C sort -u "$TMP" > generated_communities.txt

cat common_communities.txt extended_communities.txt vendor_communities.txt generated_communities.txt \
    | sed '/^[[:space:]]*$/d' | tr -d '\r' | LC_ALL=C sort -u > mega_communities.txt

printf 'Generated %s entries (%s)\n' "$(wc -l < generated_communities.txt)" "generated_communities.txt"
printf 'Merged    %s entries (%s)\n' "$(wc -l < mega_communities.txt)" "mega_communities.txt"
