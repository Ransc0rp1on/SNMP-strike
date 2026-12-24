#!/usr/bin/env bash
# SNMP-strike smoke / regression tests (no real network target required).
set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1

PASS=0
FAIL=0

pass() { printf '[PASS] %s\n' "$1"; PASS=$((PASS + 1)); }
fail() { printf '[FAIL] %s\n' "$1"; FAIL=$((FAIL + 1)); }

# 1. Bash syntax checks
syntax_ok=1
for f in snmp-strike.sh install.sh lib/*.sh core/*.sh wordlists/*.sh tests/*.sh; do
    if ! bash -n "$f" 2>/dev/null; then
        echo "Syntax error in $f"
        syntax_ok=0
    fi
done
if [ "$syntax_ok" -eq 1 ]; then pass "all shell scripts pass bash -n"; else fail "bash -n syntax check"; fi

# 2. Version / help flags
if ./snmp-strike.sh --version | grep -q "2.0.0"; then pass "--version reports 2.0.0"; else fail "--version output"; fi
if ./snmp-strike.sh --help | grep -q -- "--no-anim"; then pass "--help lists --no-anim"; else fail "--help output"; fi
if ./snmp-strike.sh --definitely-invalid >/dev/null 2>&1; then fail "invalid option should exit non-zero"; else pass "invalid option rejected"; fi

# 3. Input validation helpers
source "$ROOT/lib/network.sh"
if validate_ip "192.168.1.10" && validate_ip "08.08.08.08"; then pass "valid IPv4 addresses accepted"; else fail "valid IPv4 validation"; fi
if validate_ip "999.1.1.1"; then fail "out-of-range IPv4 rejected"; else pass "out-of-range IPv4 rejected"; fi
if validate_ip "1.2.3"; then fail "short IPv4 rejected"; else pass "short IPv4 rejected"; fi
if validate_integer "50" 1 100 && ! validate_integer "101" 1 100 && ! validate_integer "abc" 1 100; then
    pass "validate_integer bounds/type checks"
else
    fail "validate_integer bounds/type checks"
fi

source "$ROOT/lib/terminal.sh"
if validate_community_string "public" && ! validate_community_string "" && ! validate_community_string $'bad\nline'; then
    pass "community string validation"
else
    fail "community string validation"
fi

# 4. Wordlist presence/counts/dedup
declare -A min_counts=(
    [common_communities.txt]=60
    [extended_communities.txt]=300
    [vendor_communities.txt]=250
    [generated_communities.txt]=2000
    [mega_communities.txt]=2500
)
for name in "${!min_counts[@]}"; do
    file="$ROOT/wordlists/$name"
    if [ ! -s "$file" ]; then
        fail "wordlist missing/empty: $name"
        continue
    fi
    count=$(grep -cve '^[[:space:]]*$' "$file")
    unique=$(sort -u "$file" | wc -l)
    if [ "$count" -ge "${min_counts[$name]}" ] && [ "$count" -eq "$unique" ]; then
        pass "wordlist $name ($count entries, unique)"
    else
        fail "wordlist $name (count=$count unique=$unique min=${min_counts[$name]})"
    fi
done

# 5. Regression: shell metacharacters in wordlist must never execute
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"; [ -n "${LAST_VALID_FILE:-}" ] && rm -f "$LAST_VALID_FILE"' EXIT
mkdir -p "$TMP/bin" "$TMP/project"
cat > "$TMP/bin/snmpwalk" <<'FAKE'
#!/usr/bin/env bash
printf '%s\n' 'SNMPv2-MIB::sysDescr.0 = STRING: smoke-test'
exit 0
FAKE
chmod +x "$TMP/bin/snmpwalk"

PWN1="$TMP/pwned1"
PWN2="$TMP/pwned2"
{
    printf '%s\n' 'public'
    printf '%s\n' "\$(touch $PWN1)"
    printf '%s\n' "abc; touch $PWN2"
    printf '%s\n' "quote'\"test"
} > "$TMP/inject_wordlist.txt"

export PATH="$TMP/bin:$PATH"
source "$ROOT/core/bruteforcer.sh"
_PROJECT_DIR="$TMP/project"
parallel_bruteforce "127.0.0.1" "$TMP/inject_wordlist.txt" 2 > "$TMP/parallel.out" 2>&1
rc=$?

if [ "$rc" -eq 0 ] && [ -f "${LAST_VALID_FILE:-}" ]; then
    pass "parallel worker mode completed"
else
    fail "parallel worker mode (rc=$rc)"
fi
if [ ! -e "$PWN1" ] && [ ! -e "$PWN2" ]; then
    pass "wordlist shell metacharacters were not executed"
else
    fail "COMMAND INJECTION: wordlist payload executed"
fi
if [ -f "${LAST_VALID_FILE:-}" ] && grep -Fq "\$(touch $PWN1)" "$LAST_VALID_FILE" && grep -Fq "abc; touch $PWN2" "$LAST_VALID_FILE" && [ "$(wc -l < "$LAST_VALID_FILE")" -eq 4 ]; then
    pass "all literal wordlist entries processed safely"
else
    fail "literal wordlist entries were not preserved"
fi

# 6. Terminal helpers work without a TTY
if NO_COLOR=1 bash -c 'source "'"$ROOT"'/lib/terminal.sh"; display_banner >/dev/null; draw_header "TEST" >/dev/null; draw_bar_chart 5 10 "Test" >/dev/null; progress_bar 5 10 "Test" >/dev/null'; then
    pass "terminal helpers run in non-TTY mode"
else
    fail "terminal helpers in non-TTY mode"
fi

echo
echo "Passed: $PASS  Failed: $FAIL"
[ "$FAIL" -eq 0 ]
