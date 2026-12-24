# SNMP-strike Security Self-Audit (v2.0.0)

Date: 2026-12-25
Scope: Shell scripts in `snmp-strike.sh`, `install.sh`, `lib/*.sh`, `core/*.sh`, wordlists, and repository hygiene.

This audit focused on the safety and robustness of the tool itself (command injection,
unsafe process handling, input validation, file permissions, installer hygiene). It is
not a security guarantee for any target tested with the tool.

## Findings and remediation

| # | Severity | Location | Issue | Status / Fix |
|---|---|---|---|---|
| 1 | High | `core/bruteforcer.sh` (`parallel_bruteforce`) | Wordlist entries, target, and result path were interpolated into `xargs ... sh -c '...'`, allowing shell command injection from a malicious wordlist or input. | **Fixed**: worker invoked via `bash bruteforcer.sh --worker` with target/result/community passed as positional arguments; no `sh -c` interpolation. |
| 2 | High | `core/attack_engine.sh` (`start_traffic_visualization`) | `interface` and `target` were interpolated into a `bash -c "$cmd"` string launched in a terminal. Malicious interface input could execute commands. | **Fixed**: commands now use `bash -c '...' _ "$target" "$interface"` positional args; interface name regex-validated and checked against `/sys/class/net`. |
| 3 | Medium | `core/attack_engine.sh` (`stop_attack`) | `pkill -f 'snmp(walk|bulkwalk)'` and `pkill -f 'tcpdump -i.*udp port 161'` could terminate unrelated user/system processes. | **Fixed**: removed global `pkill`; only the tool's tracked process group/PIDs are stopped. |
| 4 | Medium | `core/attack_engine.sh` (`run_dos_attack`) | No validation of worker count, duration, SNMP version, or interface; no explicit authorization gate. | **Fixed**: bounded integers (workers 1-100, duration 1-300s), version `1|2c`, interface validation, and two explicit confirmation prompts. |
| 5 | Medium | Output/result handling | Output files could be world-readable; generated `valid_communities_*.txt` files containing valid communities were committed to the repo. | **Fixed**: `umask 077`, `outputs/` mode 700, result files mode 600, removed committed output files, `.gitignore` covers runtime outputs. |
| 6 | Medium | `core/monitor.sh` (`analyze_capture`) | Wrote predictable `traffic.dat` and `plot.gp` into the current working directory and removed them manually (symlink/race risk, leftover files). | **Fixed**: uses `mktemp -d` private workspace and removes it after plotting. |
| 7 | Medium | `install.sh` | Installed unused `pysnmp` via pip, installed unneeded `snmpd` server daemon, used `dpkg -l | grep -q "^ii.*$dep"` for package detection, aborted on optional package failures, duplicated MIB config lines. | **Fixed**: removed Python/pip and `snmpd` from required deps; required vs optional packages separated; `dpkg-query` status check; idempotent MIB config. |
| 8 | Low | `lib/network.sh` (`validate_ip`) | Bash arithmetic interpreted octets with leading zeros as octal (e.g. `08` errors). | **Fixed**: explicit base-10 parsing with `10#`; added `validate_integer`. |
| 9 | Low | `lib/terminal.sh` | `draw_bar_chart` divided by zero when max was 0; `tput cols` could fail or return unusual values. | **Fixed**: guarded maximum and clamped terminal width. |
| 10 | Low | Module loading | Core modules overwrote the global `SCRIPT_DIR` variable when sourced. | **Fixed**: modules use `_MODULE_DIR`/`_PROJECT_DIR`; main uses `SNMP_STRIKE_ROOT`. |
| 11 | Low | `core/scanner.sh` | Promised to launch an attack but only returned to the menu; messages were misleading. | **Fixed**: removed misleading prompt; returns findings/remediation guidance. |
| 12 | Low | Repository hygiene | Stale duplicate `common_communities.txt` at repo root and committed `valid_communities_*` outputs. | **Fixed**: removed; wordlists live under `wordlists/`. |
| 13 | Info | `core/attack_engine.sh` | Dual-use DoS/stress functionality remains by design for authorized testing. | **Mitigated**: explicit authorization warning/confirmation, bounded parameters, tracked cleanup, no global kills. Use only with written authorization. |

## Additional hardening

- All user-facing inputs for community strings reject control characters and overlong values.
- Community-string checks use `validate_community_string` and quoted SNMP arguments.
- Write-access testing requires explicit confirmation and restores the original
  `snmpEnableAuthenTraps.0` value; a failed restore is reported loudly for manual remediation.
- Vulnerability checks now distinguish exposure indicators from confirmed vulnerabilities
  and avoid claiming a CVE from an OID response alone.
- `install.sh` no longer installs unnecessary Python packages or a local SNMP daemon.
- Regression test `tests/smoke_test.sh` verifies that shell metacharacters in a wordlist
  are treated literally and never executed.

## Known limitations / safe-use guidance

- The stress/DoS module sends repeated SNMP requests and can disrupt devices/services.
  Use it only on systems you own or have explicit written authorization to test, ideally
  in an isolated lab.
- Root is needed for raw captures and UDP scanning; outputs may contain sensitive SNMP
  data and should be protected and cleaned up after the engagement.
- CVE checks are indicators only; validate device firmware/software versions against
  vendor advisories.
- Wordlists are curated defaults/pattern guesses, not exhaustive; custom lists may be
  added to `wordlists/` and are treated as data, not code.
