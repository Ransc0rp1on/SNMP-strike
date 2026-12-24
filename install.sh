#!/bin/bash
# install.sh - SNMP-strike installer
# Version: 2.0.0

set -u

GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR" || exit 1

REQUIRED_DEPS_DEB=("snmp" "nmap" "tcpdump" "iputils-ping" "coreutils" "iproute2" "findutils")
OPTIONAL_DEPS_DEB=("gnuplot" "snmp-mibs-downloader" "xterm")
REQUIRED_DEPS_ARCH=("net-snmp" "nmap" "tcpdump" "iputils" "coreutils" "iproute2" "findutils")
OPTIONAL_DEPS_ARCH=("gnuplot" "xterm")

SUDO=""
if [ "$(id -u)" -ne 0 ]; then
    SUDO="sudo"
fi

show_banner() {
    echo -e "\033[1;32m"
    cat <<'BANNER'
  ███████╗███╗   ██╗███╗   ███╗██████╗       ███████╗████████╗██████╗ ██╗██╗  ██╗███████╗
  ██╔════╝████╗  ██║████╗ ████║██╔══██╗      ██╔════╝╚══██╔══╝██╔══██╗██║██║ ██╔╝██╔════╝
  ███████╗██╔██╗ ██║██╔████╔██║██████╔╝█████╗███████╗   ██║   ██████╔╝██║█████╔╝ █████╗
  ╚════██║██║╚██╗██║██║╚██╔╝██║██╔═══╝ ╚════╝╚════██║   ██║   ██╔══██╗██║██╔═██╗ ██╔══╝
  ███████║██║ ╚████║██║ ╚═╝ ██║██║           ███████║   ██║   ██║  ██║██║██║  ██╗███████╗
  ╚══════╝╚═╝  ╚═══╝╚═╝     ╚═╝╚═╝           ╚══════╝   ╚═╝   ╚═╝  ╚═╝╚═╝╚═╝  ╚═╝╚══════╝
BANNER
    echo -e "\033[0m"
    echo -e "SNMP Security Assessment Toolkit v2.0.0"
    echo -e "Created by: \033[1;32mRansc0rp1on\033[0m & \033[1;32mV3CTARUS\033[0m"
    echo -e "  \033[0;36mhttps://github.com/Ransc0rp1on\033[0m  \033[0;36mhttps://github.com/V3CTARUS\033[0m"
    echo "----------------------------------------------------------"
}

detect_os() {
    echo -e "${CYAN}[*] Detecting operating system...${NC}"
    if [ -f /etc/arch-release ]; then
        echo "-> Arch Linux based system detected."
        PKG_MANAGER="pacman"
        DEPENDENCIES=("${REQUIRED_DEPS_ARCH[@]}")
        OPTIONAL_DEPS=("${OPTIONAL_DEPS_ARCH[@]}")
        return
    fi
    if [ -f /etc/os-release ]; then
        # shellcheck disable=SC1091
        . /etc/os-release
        if [[ "${ID:-}" == "debian" || "${ID:-}" == "ubuntu" || "${ID_LIKE:-}" == *"debian"* ]]; then
            echo "-> Debian/Ubuntu based system detected."
            PKG_MANAGER="apt"
            DEPENDENCIES=("${REQUIRED_DEPS_DEB[@]}")
            OPTIONAL_DEPS=("${OPTIONAL_DEPS_DEB[@]}")
        elif [[ "${ID:-}" == "arch" || "${ID:-}" == "manjaro" || "${ID_LIKE:-}" == *"arch"* ]]; then
            echo "-> Arch Linux based system detected."
            PKG_MANAGER="pacman"
            DEPENDENCIES=("${REQUIRED_DEPS_ARCH[@]}")
            OPTIONAL_DEPS=("${OPTIONAL_DEPS_ARCH[@]}")
        else
            echo -e "${RED}[-] Unsupported operating system: ${ID:-unknown}${NC}"
            exit 1
        fi
    else
        echo -e "${RED}[-] Cannot detect operating system. Exiting.${NC}"
        exit 1
    fi
}

is_installed() {
    local pkg=$1
    if [ "$PKG_MANAGER" = "apt" ]; then
        dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null | grep -q "install ok installed"
    else
        pacman -Qi "$pkg" >/dev/null 2>&1
    fi
}

install_one() {
    local pkg=$1
    if [ "$PKG_MANAGER" = "apt" ]; then
        $SUDO apt-get install -y "$pkg"
    else
        $SUDO pacman -S --noconfirm "$pkg"
    fi
}

install_dependencies() {
    echo -e "${CYAN}[*] Updating package lists...${NC}"
    if [ "$PKG_MANAGER" = "apt" ]; then
        $SUDO apt-get update >/dev/null
    else
        $SUDO pacman -Sy --noconfirm >/dev/null 2>&1
    fi

    echo -e "${CYAN}[*] Installing required dependencies...${NC}"
    local dep
    for dep in "${DEPENDENCIES[@]}"; do
        if is_installed "$dep"; then
            echo -e "-> ${GREEN}$dep${NC} is already installed."
        else
            echo -e "-> ${YELLOW}$dep${NC} is not installed. Installing..."
            if ! install_one "$dep"; then
                echo -e "${RED}[-] Failed to install $dep. Please install manually.${NC}"
                exit 1
            fi
            echo -e "-> ${GREEN}$dep${NC} installed successfully."
        fi
    done

    echo -e "${CYAN}[*] Installing optional dependencies (failures are non-fatal)...${NC}"
    for dep in "${OPTIONAL_DEPS[@]}"; do
        if is_installed "$dep"; then
            echo -e "-> ${GREEN}$dep${NC} is already installed."
            continue
        fi
        if install_one "$dep" >/dev/null 2>&1; then
            echo -e "-> ${GREEN}$dep${NC} installed (optional)."
        else
            echo -e "-> ${YELLOW}$dep${NC} could not be installed; optional feature may be skipped."
        fi
    done

    if [ "$PKG_MANAGER" = "apt" ]; then
        echo -e "${CYAN}[*] Configuring SNMP MIBs for Debian/Ubuntu...${NC}"
        if command -v download-mibs >/dev/null 2>&1; then
            $SUDO download-mibs >/dev/null 2>&1 || echo -e "${YELLOW}[!] download-mibs failed; numeric OIDs still work.${NC}"
        else
            echo -e "${YELLOW}[!] download-mibs not available, skipping MIB configuration${NC}"
        fi
    elif [ "$PKG_MANAGER" = "pacman" ]; then
        echo -e "${CYAN}[*] Configuring SNMP MIBs for Arch Linux...${NC}"
        $SUDO mkdir -p /etc/snmp
        if [ -f /etc/snmp/snmp.conf ]; then
            $SUDO sed -i 's/^#mibs/mibs/' /etc/snmp/snmp.conf 2>/dev/null || true
            if ! grep -q '^mibdirs' /etc/snmp/snmp.conf; then
                echo "mibdirs /usr/share/snmp/mibs" | $SUDO tee -a /etc/snmp/snmp.conf >/dev/null
            fi
        else
            echo "mibdirs /usr/share/snmp/mibs" | $SUDO tee /etc/snmp/snmp.conf >/dev/null
        fi
        echo "-> You may need to restart your terminal for MIB changes to take effect."
    fi
}

if [ "$(id -u)" -ne 0 ]; then
    echo -e "${YELLOW}[*] This script uses sudo to install packages. Please enter your password when prompted.${NC}"
fi

show_banner
detect_os
install_dependencies

echo -e "${CYAN}[*] Setting up directory structure and permissions...${NC}"
umask 077
mkdir -p outputs wordlists
chmod 700 outputs

if [ -x wordlists/build_lists.sh ]; then
    (cd wordlists && ./build_lists.sh) >/dev/null || echo -e "${YELLOW}[!] Wordlist build script failed; using committed lists.${NC}"
fi

if [ ! -f wordlists/common_communities.txt ]; then
    cat > wordlists/common_communities.txt <<'WORDLIST'
public
private
admin
snmp
manager
read
write
cisco
router
switch
network
security
monitor
guest
default
password
snmpd
snmptrap
ro
rw
WORDLIST
    echo -e "-> Created fallback community wordlist."
fi

chmod +x snmp-strike.sh
for f in core/*.sh lib/*.sh wordlists/*.sh; do
    [ -f "$f" ] && chmod +x "$f"
done

echo -e "${GREEN}\n[+] Installation complete!${NC}"
echo -e "    Run the tool using: ${YELLOW}./snmp-strike.sh${NC}"
echo -e "    Help / options:     ${YELLOW}./snmp-strike.sh --help${NC}"
echo -e "    For debug mode:     ${YELLOW}DEBUG=true ./snmp-strike.sh${NC}"
echo -e "    Disable animation:  ${YELLOW}./snmp-strike.sh --no-anim${NC}"
