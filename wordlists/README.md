# SNMP-strike Wordlists

Curated SNMP community-string wordlists for authorized brute-force/community testing.

| File | Entries | Purpose |
|---|---:|---|
| `common_communities.txt` | 68 | Fast default scan: common defaults, roles, and vendor basics |
| `extended_communities.txt` | 311 | Broader role, organization, service, infrastructure, and default-credential names |
| `vendor_communities.txt` | 260 | Vendor/device defaults (Cisco, Juniper, Fortinet, MikroTik, Ubiquiti, HP, Dell, printers, ICS/SCADA, etc.) |
| `generated_communities.txt` | 2,119 | Pattern variants: base words + common suffixes (`1`, `123`, `2024`, `_ro`, `_rw`, `admin`, etc.) |
| `mega_communities.txt` | 2,563 | Merge of all bundled lists, deduplicated |

## Usage

The interactive menu (`Brute-force Community`, option 3) automatically lists every
`*.txt` file in this directory with its entry count, plus an option to enter a custom path.
Keep custom wordlists here and they will appear in the selector automatically.

Direct CLI usage:

```bash
./core/bruteforcer.sh <target_ip> wordlists/common_communities.txt 1
./core/bruteforcer.sh <target_ip> wordlists/mega_communities.txt 20
```

The third argument is the number of concurrent workers (1 = sequential, 2-50 = parallel).
`SNMP_TIMEOUT` controls the per-attempt timeout (default `2` seconds):

```bash
SNMP_TIMEOUT=1 ./core/bruteforcer.sh 192.168.1.10 wordlists/extended_communities.txt 10
```

## Rebuilding generated lists

```bash
./build_lists.sh
```

This regenerates `generated_communities.txt` and `mega_communities.txt` from the curated
sources. Add your own curated words to `extended_communities.txt` or
`vendor_communities.txt` and rerun the script to include them in the mega list.

## Authorized use only

These lists are for authorized security testing and lab environments. Only test SNMP
devices you own or have explicit written permission to assess.
