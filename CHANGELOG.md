# Changelog

All notable changes to SNMP-strike are documented here.

## [2.0.0] - 2026-12-25

### Added
- Expanded wordlist suite under `wordlists/`:
  - `common_communities.txt` (68 entries, fast default scan)
  - `extended_communities.txt` (311 curated role/org/service names)
  - `vendor_communities.txt` (260 vendor/device defaults)
  - `generated_communities.txt` (2,119 pattern variants)
  - `mega_communities.txt` (2,563 merged, deduplicated entries)
  - `wordlists/build_lists.sh` to regenerate generated/merged lists
  - `wordlists/README.md` with usage and size details
- Interactive wordlist picker in the brute-force menu: bundled lists auto-discovered with entry counts, plus custom path support.
- Safe parallel brute-force mode (1-50 workers) using positional worker arguments instead of shell interpolation.
- Brute-force progress bar, timing, and result counts; results saved with secure permissions (`umask 077`, mode 600).
- Terminal UI overhaul: neon gradient banner, optional boot animation, typewriter boot lines, spinner helpers, boxed headers/menus, status bar, improved progress bars and bar charts, `--no-anim` / `--no-color` flags and environment controls.
- `--version` and `--help` CLI flags.
- `SNMP_TIMEOUT` environment variable (1-30s) for brute-force/scan attempts.
- `docs/SECURITY-AUDIT.md` documenting findings and fixes.
- `tests/smoke_test.sh` regression tests (syntax, validation, wordlist counts, injection regression test).
- Tag-triggered GitHub Actions release workflow.

### Security fixes
- **Command injection (High)**: rewrote `parallel_bruteforce` so wordlist entries, target IP, and result paths are passed as positional arguments; no shell code interpolation.
- **Command injection (High)**: rewrote traffic visualization terminal launch to pass target/interface as positional bash arguments and validate interface names.
- **Dangerous process cleanup (Medium)**: removed global `pkill -f 'snmp(walk|bulkwalk)'` / `pkill -f tcpdump`; only tracked PIDs/process groups started by the tool are terminated.
- **Input validation (Medium)**: strict validation for workers (1-100 stress test / 1-50 brute-force), duration (1-300s), SNMP version (`1|2c`), interfaces, and community strings.
- **Sensitive file permissions (Medium)**: outputs directory mode 700, result/report files mode 600, agent umask 077; removed accidentally committed `valid_communities_*.txt` files from the repository.
- **Temp-file handling (Medium)**: `monitor.sh` now uses a private `mktemp -d` workspace with cleanup instead of writing `traffic.dat`/`plot.gp` in the current directory.
- **Installer hygiene (Medium)**: removed unused `pysnmp` pip install and unnecessary `snmpd` daemon dependency; replaced `dpkg -l | grep` checks with `dpkg-query`; optional packages no longer abort installation; MIB config avoids duplicate entries.
- **Portability/robustness (Low)**: fixed IPv4 validation with leading-zero octets (`10#` parsing), division-by-zero in bar charts, `tput` failures, and module `SCRIPT_DIR` clobbering.
- Removed stale duplicate root `common_communities.txt` and committed result files.

### Changed
- Modules use private `_MODULE_DIR`/`_PROJECT_DIR` variables instead of clobbering the main `SCRIPT_DIR`.
- Default scanner now uses the bundled common wordlist (68 entries) with progress output.
- Vulnerability checks use clearer exposure-indicator wording and verify restoration of `snmpEnableAuthenTraps.0`.
- Write-access test now requires explicit confirmation before any `snmpset`.
- Stress test module adds authorization confirmation, stronger warnings, and bounded parameters.
- Updated README with new wordlists, CLI flags, module usage, and security references.

## [1.1] - 2025-09-21

- Fixed library sourcing paths, scanner false positives, SNMPv3 probe, DoS worker cleanup, capture paths, monitor math, and write-access OID.

## [1.0]

- Initial release.
