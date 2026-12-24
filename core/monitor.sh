#!/bin/bash
# core/monitor.sh
# Authors: Ransc0rp1on & V3CTARUS
# Version: 2.0.0

_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_PROJECT_DIR="$(cd "$_MODULE_DIR/.." && pwd)"
source "$_MODULE_DIR/../lib/terminal.sh"
source "$_MODULE_DIR/../lib/network.sh"

# Function to monitor live traffic
monitor_traffic() {
    local interface=$1
    local packet_count=0
    local total_length=0
    local start_time elapsed packet_rate data_rate length line

    if [[ ! "$interface" =~ ^[a-zA-Z0-9_.:-]+$ ]] || [ ! -d "/sys/class/net/$interface" ]; then
        error_msg "Interface $interface not found or invalid!"
        return 1
    fi

    draw_header "LIVE TRAFFIC MONITOR"
    info_msg "Monitoring interface: $interface"
    info_msg "Press Ctrl+C to stop"

    start_time=$SECONDS
    tcpdump -l -i "$interface" "udp port 161" 2>/dev/null | \
    while IFS= read -r line; do
        length=$(echo "$line" | grep -oP 'length \K[0-9]+' || true)
        ((packet_count++)) || true
        total_length=$((total_length + ${length:-0}))
        elapsed=$((SECONDS - start_time))

        packet_rate=0
        data_rate=0
        [ "$elapsed" -gt 0 ] && packet_rate=$((packet_count / elapsed))
        [ "$elapsed" -gt 0 ] && data_rate=$((total_length / elapsed))

        clear
        draw_header "LIVE SNMP TRAFFIC"
        echo -e "  Interface: ${NEON_CYAN}$interface${NC}"
        echo -e "  Duration: ${YELLOW}${elapsed}s${NC}"
        echo "--------------------------------------------------"
        echo -e "  Total Packets: ${NEON_GREEN}$packet_count${NC}"
        echo -e "  Total Data: ${NEON_GREEN}$((total_length / 1024)) KB${NC}"
        echo -e "  Packet Rate: ${NEON_GREEN}$packet_rate packets/s${NC}"
        echo -e "  Data Rate: ${NEON_GREEN}$((data_rate / 1024)) KB/s${NC}"
        echo "--------------------------------------------------"
        echo -e "  ${YELLOW}Last Packet:${NC}"
        echo "  $line"

        draw_bar_chart $((packet_rate > 100 ? 100 : packet_rate)) 100 "Packet Rate"
        draw_bar_chart $((data_rate > 1024 ? 100 : data_rate / 10)) 100 "Data Rate (KB/s)"
    done
}

# Function to analyze capture file
analyze_capture() {
    local capture_file=$1
    local packet_count first_packet last_packet first_ts last_ts first_epoch last_epoch duration total_bytes
    local tmpdir

    if [ ! -f "$capture_file" ] || [ ! -r "$capture_file" ]; then
        error_msg "Capture file not found or not readable: $capture_file"
        return 1
    fi

    draw_header "PCAP ANALYSIS"
    info_msg "File: $capture_file"

    packet_count=$(tcpdump -r "$capture_file" 2>/dev/null | wc -l)
    first_packet=$(tcpdump -r "$capture_file" -c 1 2>/dev/null)
    last_packet=$(tcpdump -r "$capture_file" 2>/dev/null | tail -1)

    first_ts=$(tcpdump -tttt -r "$capture_file" -c 1 2>/dev/null | awk '{print $1, $2}' | cut -d. -f1)
    last_ts=$(tcpdump -tttt -r "$capture_file" 2>/dev/null | awk '{print $1, $2}' | tail -1 | cut -d. -f1)
    first_epoch=$(date -d "$first_ts" +%s 2>/dev/null || echo 0)
    last_epoch=$(date -d "$last_ts" +%s 2>/dev/null || echo 0)
    duration=0
    if [ "$last_epoch" -ge "$first_epoch" ] 2>/dev/null; then
        duration=$((last_epoch - first_epoch))
    fi

    total_bytes=$(tcpdump -r "$capture_file" -n 2>/dev/null | \
        grep -oP 'length \K[0-9]+' | \
        awk '{s+=$1} END {print s+0}')
    [ -z "$total_bytes" ] && total_bytes=0

    echo -e "\n${BLUE}Summary:${NC}"
    echo "Total packets: $packet_count"
    echo "Duration: ${duration}s"
    echo "Total data: $((total_bytes / 1024)) KB"
    if [ "$duration" -gt 0 ]; then
        echo "Avg packet rate: $((packet_count / duration)) pps"
        echo "Avg data rate: $((total_bytes / duration / 1024)) KB/s"
    fi
    echo "First packet: $first_packet"
    echo "Last packet: $last_packet"

    echo -e "\n${BLUE}Top Sources:${NC}"
    tcpdump -r "$capture_file" -nn 2>/dev/null | \
        awk '{ ip=$3; sub(/\.[0-9]+$/, "", ip); print ip }' | \
        grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' | \
        sort | uniq -c | sort -nr | head -5

    if command -v gnuplot &>/dev/null; then
        info_msg "Generating traffic graph..."
        tmpdir=$(mktemp -d) || {
            warning_msg "Could not create temp directory; skipping graph."
            return 0
        }
        tcpdump -tttt -r "$capture_file" 2>/dev/null | \
            awk '{print $1" "$2}' | \
            cut -d. -f1 | \
            uniq -c | \
            awk '{print $2" "$3, $1}' > "$tmpdir/traffic.dat"

        cat > "$tmpdir/plot.gp" << EOL
set terminal dumb
set title "SNMP Traffic Over Time"
set xdata time
set timefmt "%Y-%m-%d %H:%M:%S"
set format x "%H:%M"
set xlabel "Time"
set ylabel "Packets/Minute"
plot "$tmpdir/traffic.dat" using 1:2 with lines title "SNMP Traffic"
EOL

        echo -e "\n${BLUE}Traffic Graph:${NC}"
        if [ -s "$tmpdir/traffic.dat" ]; then
            gnuplot "$tmpdir/plot.gp" 2>/dev/null
        else
            warning_msg "No packets found in capture; skipping graph."
        fi
        rm -rf "$tmpdir"
    else
        warning_msg "gnuplot not installed. Skipping graph generation."
    fi
}
