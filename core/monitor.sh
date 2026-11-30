#!/bin/bash
# core/monitor.sh
# Authors: ransc0rp1on & 6umi1029

# Resolve this script's location so library paths work whether this file is
# sourced from snmp-strike.sh or executed directly.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/terminal.sh"

# Function to monitor live traffic
monitor_traffic() {
    local interface=$1
    
    draw_header "LIVE TRAFFIC MONITOR"
    info_msg "Monitoring interface: $interface"
    info_msg "Press Ctrl+C to stop"
    
    # Check if interface exists
    if ! ip link show "$interface" &>/dev/null; then
        error_msg "Interface $interface not found!"
        return 1
    fi
    
    # Initialize counters
    local packet_count=0
    local total_length=0
    local start_time=$SECONDS
    
    # Start live capture
    tcpdump -l -i "$interface" "udp port 161" 2>/dev/null | \
    while read -r line; do
        # Extract relevant info
        local length=$(echo "$line" | grep -oP 'length \K[0-9]+')
        
        # Update stats
        ((packet_count++))
        total_length=$((total_length + ${length:-0}))
        local elapsed=$((SECONDS - start_time))
        
        # Calculate rates
        local packet_rate=0
        local data_rate=0
        [ $elapsed -gt 0 ] && packet_rate=$((packet_count / elapsed))
        [ $elapsed -gt 0 ] && data_rate=$((total_length / elapsed))
        
        # Update screen
        clear
        draw_header "LIVE SNMP TRAFFIC"
        echo -e "  Interface: ${CYAN}$interface${NC}"
        echo -e "  Duration: ${YELLOW}${elapsed}s${NC}"
        echo "--------------------------------------------------"
        echo -e "  Total Packets: ${GREEN}$packet_count${NC}"
        echo -e "  Total Data: ${GREEN}$((total_length / 1024)) KB${NC}"
        echo -e "  Packet Rate: ${GREEN}$packet_rate packets/s${NC}"
        echo -e "  Data Rate: ${GREEN}$((data_rate / 1024)) KB/s${NC}"
        echo "--------------------------------------------------"
        echo -e "  ${YELLOW}Last Packet:${NC}"
        echo "  $line"
        
        # Draw simple bar chart for rates
        draw_bar_chart $((packet_rate > 100 ? 100 : packet_rate)) 100 "Packet Rate"
        draw_bar_chart $((data_rate > 1024 ? 100 : data_rate / 10)) 100 "Data Rate (KB/s)"
        
    done
}

# Function to analyze capture file
analyze_capture() {
    local capture_file=$1
    
    if [ ! -f "$capture_file" ]; then
        error_msg "Capture file not found: $capture_file"
        return 1
    fi
    
    draw_header "PCAP ANALYSIS"
    info_msg "File: $capture_file"
    
    # Basic stats
    local packet_count=$(tcpdump -r "$capture_file" 2>/dev/null | wc -l)
    local first_packet=$(tcpdump -r "$capture_file" -c 1 2>/dev/null)
    local last_packet=$(tcpdump -r "$capture_file" 2>/dev/null | tail -1)

    # Duration = difference between first and last packet timestamps
    local first_ts last_ts first_epoch last_epoch duration=0
    first_ts=$(tcpdump -tttt -r "$capture_file" -c 1 2>/dev/null | awk '{print $1, $2}' | cut -d. -f1)
    last_ts=$(tcpdump -tttt -r "$capture_file" 2>/dev/null | awk '{print $1, $2}' | tail -1 | cut -d. -f1)
    first_epoch=$(date -d "$first_ts" +%s 2>/dev/null || echo 0)
    last_epoch=$(date -d "$last_ts" +%s 2>/dev/null || echo 0)
    if [ "$last_epoch" -ge "$first_epoch" ] 2>/dev/null; then
        duration=$((last_epoch - first_epoch))
    fi

    # Data volume: sum of on-the-wire frame lengths
    local total_bytes=$(tcpdump -r "$capture_file" -n 2>/dev/null | \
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

    # Top talkers
    echo -e "\n${BLUE}Top Sources:${NC}"
    tcpdump -r "$capture_file" -nn 2>/dev/null | \
        awk '{ ip=$3; sub(/\.[0-9]+$/, "", ip); print ip }' | \
        grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' | \
        sort | uniq -c | sort -nr | head -5
    
    # Generate traffic graph
    if command -v gnuplot &>/dev/null; then
        info_msg "Generating traffic graph..."
        
        # Extract packet timeline
        tcpdump -tttt -r "$capture_file" 2>/dev/null | \
            awk '{print $1" "$2}' | \
            cut -d. -f1 | \
            uniq -c | \
            awk '{print $2" "$3, $1}' > traffic.dat
        
        # Create plot script
        cat > plot.gp << 'EOL'
set terminal dumb
set title "SNMP Traffic Over Time"
set xdata time
set timefmt "%Y-%m-%d %H:%M:%S"
set format x "%H:%M"
set xlabel "Time"
set ylabel "Packets/Minute"
plot "traffic.dat" using 1:2 with lines title "SNMP Traffic"
EOL
        
        # Plot graph
        echo -e "\n${BLUE}Traffic Graph:${NC}"
        gnuplot plot.gp 2>/dev/null
        rm plot.gp traffic.dat
    else
        warning_msg "gnuplot not installed. Skipping graph generation."
    fi
}