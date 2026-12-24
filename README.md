# SNMP-strike — SNMP Security Assessment Toolkit

**v2.0.0**

```
  ███████╗███╗   ██╗███╗   ███╗██████╗       ███████╗████████╗██████╗ ██╗██╗  ██╗███████╗
  ██╔════╝████╗  ██║████╗ ████║██╔══██╗      ██╔════╝╚══██╔══╝██╔══██╗██║██║ ██╔╝██╔════╝
  ███████╗██╔██╗ ██║██╔████╔██║██████╔╝█████╗███████╗   ██║   ██████╔╝██║█████╔╝ █████╗
  ╚════██║██║╚██╗██║██║╚██╔╝██║██╔═══╝ ╚════╝╚════██║   ██║   ██╔══██╗██║██╔═██╗ ██╔══╝
  ███████║██║ ╚████║██║ ╚═╝ ██║██║           ███████║   ██║   ██║  ██║██║██║  ██╗███████╗
  ╚══════╝╚═╝  ╚═══╝╚═╝     ╚═╝╚═╝           ╚══════╝   ╚═╝   ╚═╝  ╚═╝╚═╝╚═╝  ╚═╝╚══════╝
```

SNMP-strike is a comprehensive security assessment toolkit for testing SNMP (Simple Network Management Protocol) implementations. It provides scanning, community-string testing, enumeration, misconfiguration checks, live traffic monitoring, and authorized stress testing for SNMP-enabled devices.

> ⚠️ **Authorized testing only.** Only run this tool against systems you own or have explicit written permission to assess. The stress-test module can disrupt devices and services.

## Credits

- **Ransc0rp1on** — [https://github.com/Ransc0rp1on](https://github.com/Ransc0rp1on)
- **V3CTARUS** — [https://github.com/V3CTARUS](https://github.com/V3CTARUS)

## Features

- **Community String Scanner** — checks the bundled common list for default/exposed strings
- **Brute-force Engine** — sequential or safe parallel mode (1–50 workers), progress display, custom wordlist support
- **Large Wordlist Suite** — 2,563-entry merged list plus focused lists (common, extended, vendor, generated)
- **Interactive Wordlist Picker** — auto-discovers all `wordlists/*.txt` with live entry counts
- **SNMP Enumeration** — numeric OIDs (works without MIB files), saves full report and key summary
- **Vulnerability Checks** — common/default strings, SNMPv1 risk, reversible write-access test, CVE indicators
- **Traffic Monitoring** — live SNMP traffic stats, PCAP analysis, optional gnuplot graph
- **Hacker-style Terminal UI** — neon banner, boot animation, spinners, boxed menus, progress bars, status bar
- **Safety Hardening** — input validation, secure output permissions, no unsafe shell interpolation, tracked process cleanup
- **Cross-Platform** — Debian/Ubuntu and Arch-based Linux

## Installation

### Prerequisites

- Net-SNMP tools (`snmpwalk`, `snmpget`, `snmpset`, `snmpbulkwalk`)
- `nmap`, `tcpdump`, `iproute2`, `iputils`, `coreutils`, `findutils`
- Optional: `gnuplot` (traffic graphs), `xterm`/terminal emulator (separate visualization window)

### Automated Installation

```bash
git clone https://github.com/Ransc0rp1on/SNMP-strike.git
cd SNMP-strike
chmod +x install.sh
sudo ./install.sh
```

The installer detects Debian/Ubuntu or Arch, installs required dependencies, installs optional
packages without failing the install, configures MIB paths, rebuilds wordlists, and sets safe
permissions on `outputs/`.

### Manual Installation

**Debian/Ubuntu:**

```bash
sudo apt update
sudo apt install snmp nmap tcpdump gnuplot iputils-ping coreutils iproute2 findutils
```

**Arch-based:**

```bash
sudo pacman -Syu
sudo pacman -S net-snmp nmap tcpdump gnuplot iputils coreutils iproute2 findutils
```

> Python/pip and `pysnmp` are **not** required and are no longer installed.

## Usage

```bash
sudo ./snmp-strike.sh
```

The interactive menu provides:

1. **Target Configuration** — validate target IP and check reachability/SNMP port
2. **Community String Scanner** — test common/default community strings
3. **Brute-force Community String** — choose from bundled/custom wordlists and worker count
4. **SNMP Enumeration** — dump system, interface, ARP, process, software, and storage OIDs
5. **DoS Stress Test** — authorized, bounded stress test with explicit confirmation
6. **Vulnerability Checks** — common strings, SNMPv1, write access, CVE indicators
7. **Real-time Monitoring** — live UDP/161 capture or PCAP analysis
8. **Exit**

### Command-line options

```bash
./snmp-strike.sh --version     # show version
./snmp-strike.sh --help        # usage and environment variables
./snmp-strike.sh --no-anim     # disable boot animation/effects
./snmp-strike.sh --no-color    # disable ANSI colors
```

Environment variables:

| Variable | Default | Description |
|---|---|---|
| `DEBUG=true` | `false` | Enable debug messages |
| `SNMP_STRIKE_NO_ANIM=1` | `0` | Disable animations |
| `SNMP_STRIKE_NO_COLOR=1` | `0` | Disable colors |
| `SNMP_TIMEOUT=2` | `2` | Per-attempt SNMP timeout in seconds (1–30) |

### Wordlists

| File | Entries | Use case |
|---|---:|---|
| `wordlists/common_communities.txt` | 68 | Fast default check |
| `wordlists/extended_communities.txt` | 311 | Broad role/org/service names |
| `wordlists/vendor_communities.txt` | 260 | Device/vendor defaults |
| `wordlists/generated_communities.txt` | 2,119 | Pattern variants (base + suffix) |
| `wordlists/mega_communities.txt` | 2,563 | Full merged list (large) |

All `wordlists/*.txt` files appear automatically in the brute-force wordlist selector.
See [`wordlists/README.md`](wordlists/README.md) for details and rebuild instructions.

Example direct CLI usage:

```bash
# Scan with the fast list (1 worker)
./core/bruteforcer.sh 192.168.1.10 wordlists/common_communities.txt 1

# Parallel brute-force with the large merged list
SNMP_TIMEOUT=1 ./core/bruteforcer.sh 192.168.1.10 wordlists/mega_communities.txt 20
```

> Larger lists can take a long time. Estimate roughly `entries × timeout / workers` seconds
> (worst case) before running a 2,000+ entry list.

### Module examples

```bash
# Run a stress test on an authorized target
sudo ./snmp-strike.sh   # option 5, explicit authorization prompts apply

# Enable debug mode
DEBUG=true ./snmp-strike.sh
```

## Reports and output

- Runtime outputs are stored in `outputs/` (mode `700`, files mode `600`)
- Enumeration report: `outputs/enum_<target>_<timestamp>_<pid>.txt`
- Key summary: `outputs/summary_<target>_<timestamp>_<pid>.txt`
- Valid communities: `outputs/valid_communities_<timestamp>_<pid>.txt`
- Capture files: `outputs/capture_<timestamp>_<pid>.pcap`
- `outputs/` and generated results are gitignored

## Security

The v2.0.0 release includes a security self-audit. See [`docs/SECURITY-AUDIT.md`](docs/SECURITY-AUDIT.md)
for full findings and remediation (command-injection fixes, process cleanup, input validation,
file permissions, temp-file handling, and installer hygiene).

Run the regression smoke tests:

```bash
bash tests/smoke_test.sh
```

## Troubleshooting

- **Permission denied / raw socket errors:** run with `sudo`; packet capture and UDP scanning need privileges.
- **SNMP tools not found:** rerun `sudo ./install.sh` or install Net-SNMP manually.
- **No traffic visualization window:** install a graphical terminal (`xterm`, `konsole`, etc.) or rely on the in-terminal capture view.
- **Interface not found:** specify a valid interface from `ip link` (e.g. `eth0`, `wlan0`, `any` for capture).
- **Slow brute-force:** use more workers (2–50), lower `SNMP_TIMEOUT`, or start with a focused wordlist.

## Changelog

See [`CHANGELOG.md`](CHANGELOG.md).
