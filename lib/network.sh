#!/bin/bash
# lib/network.sh
# Authors: Ransc0rp1on & V3CTARUS
# Version: 2.0.0

# Validate an IPv4 address format.
validate_ip() {
    local ip=$1
    if [[ $ip =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ ]]; then
        IFS='.' read -r -a octets <<< "$ip"
        if (( 10#${octets[0]} <= 255 && 10#${octets[1]} <= 255 && \
              10#${octets[2]} <= 255 && 10#${octets[3]} <= 255 )); then
            return 0
        fi
    fi
    return 1
}

# Validate a non-negative/positive integer within optional bounds.
# Usage: validate_integer value [min] [max]
validate_integer() {
    local value=$1
    local min=${2:-0}
    local max=${3:-2147483647}
    [[ "$value" =~ ^[0-9]+$ ]] || return 1
    (( 10#$value >= min && 10#$value <= max ))
}

# Reject empty, overlong, or control-character community strings.
validate_community_string() {
    local comm=$1
    [ -n "$comm" ] || return 1
    [ "${#comm}" -le 255 ] || return 1
    if [[ "$comm" =~ [[:cntrl:]] ]]; then
        return 1
    fi
    return 0
}

# Check if a host is alive using ping.
is_alive() {
    local target=$1
    ping -c 1 -W 1 "$target" >/dev/null 2>&1
    return $?
}

# Check if the SNMP port (161/udp) is open on a target.
is_snmp_open() {
    local target=$1
    nmap -sU -p 161 -Pn --host-timeout 10s "$target" 2>/dev/null | grep -q "161/udp[[:space:]]*open"
    return $?
}

# Get the default network interface.
get_default_interface() {
    local iface=""
    iface=$(ip route get 8.8.8.8 2>/dev/null | awk '{for (i=1; i<=NF; i++) if ($i=="dev") {print $(i+1); exit}}')
    if [ -z "$iface" ]; then
        iface=$(ip route show default 2>/dev/null | awk '{for (i=1; i<=NF; i++) if ($i=="dev") {print $(i+1); exit}}')
    fi
    echo "${iface:-eth0}"
}

# Validate CIDR notation.
validate_cidr() {
    local cidr=$1
    if [[ ! "$cidr" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}/[0-9]{1,2}$ ]]; then
        return 1
    fi
    if command -v ipcalc &>/dev/null; then
        ipcalc -c "$cidr" >/dev/null 2>&1
        return $?
    fi
    local ip mask
    IFS='/' read -r ip mask <<< "$cidr"
    if ! validate_integer "$mask" 0 32; then
        return 1
    fi
    validate_ip "$ip"
    return $?
}

# Get the IPv4 address of a specified interface.
get_interface_ip() {
    local interface=$1
    ip -4 addr show "$interface" 2>/dev/null | awk '/inet / {print $2}' | cut -d'/' -f1
}

# Check if a specific port is in use.
check_port() {
    local port=$1
    validate_integer "$port" 1 65535 || return 1
    ss -tuln 2>/dev/null | grep -q ":$port "
    return $?
}
