#!/usr/bin/env bash
set -Eeuo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MONITOR="$ROOT/bin/mango-clonehero-session-watch"

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
assert_eq() { [[ "$1" == "$2" ]] || fail "$3 (expected '$2', got '$1')"; }

setup() {
    if [[ -n "${TEST_TMP:-}" ]]; then
        rm -rf -- "$TEST_TMP"
    fi
    TEST_TMP=$(mktemp -d)
    trap 'rm -rf -- "${TEST_TMP:-}"' EXIT
    export TEST_TMP
    mkdir -p "$TEST_TMP/home/Games/Clone Hero" "$TEST_TMP/proc" "$TEST_TMP/mock-bin"
    export TEST_GAME_EXE="$TEST_TMP/home/Games/Clone Hero/clonehero"
    : > "$TEST_GAME_EXE"
    export TEST_PROC_ROOT="$TEST_TMP/proc"
    export TEST_PIDS="$TEST_TMP/pids"
    export TEST_REGISTERED="$TEST_TMP/registered"
    export TEST_REQUESTS="$TEST_TMP/requests"
    export TEST_INHIBIT_LOG="$TEST_TMP/inhibit.log"
    export TEST_SLEEP_COUNT="$TEST_TMP/sleep-count"
    export TEST_SLEEP_STATES="$TEST_TMP/sleep-states"
    : > "$TEST_PIDS"; : > "$TEST_REGISTERED"; : > "$TEST_REQUESTS"
    : > "$TEST_INHIBIT_LOG"; printf '0\n' > "$TEST_SLEEP_COUNT"
    : > "$TEST_SLEEP_STATES"

    cat > "$TEST_TMP/mock-bin/pgrep" <<'MOCK'
#!/usr/bin/env bash
cat "$TEST_PIDS"
MOCK
    cat > "$TEST_TMP/mock-bin/gamemoded" <<'MOCK'
#!/usr/bin/env bash
set -u
case "$1" in
  --status=*)
    pid=${1#--status=}
    if grep -Fxq "$pid" "$TEST_REGISTERED"; then
      printf 'gamemode is active and [%s] registered\n' "$pid"
    else
      printf 'gamemode is inactive\n'
    fi
    ;;
  --request=*)
    pid=${1#--request=}
    printf '%s\n' "$pid" >> "$TEST_REQUESTS"
    if [[ "${TEST_FAIL_FIRST_REQUEST:-0}" == 1 && $(wc -l < "$TEST_REQUESTS") -eq 1 ]]; then
      echo 'simulated request failure' >&2
      exit 1
    fi
    grep -Fxq "$pid" "$TEST_REGISTERED" || printf '%s\n' "$pid" >> "$TEST_REGISTERED"
    echo 'request succeeded'
    ;;
  *) exit 2 ;;
esac
MOCK
    cat > "$TEST_TMP/mock-bin/systemd-inhibit" <<'MOCK'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$TEST_INHIBIT_LOG"
while (($#)); do
  if [[ "$1" == -- ]]; then shift; break; fi
  shift
done
exec "$@"
MOCK
    cat > "$TEST_TMP/mock-bin/sleep" <<'MOCK'
#!/usr/bin/env bash
count=$(cat "$TEST_SLEEP_COUNT")
count=$((count + 1))
printf '%s\n' "$count" > "$TEST_SLEEP_COUNT"
next=$(sed -n "${count}p" "$TEST_SLEEP_STATES")
printf '%s\n' "$next" > "$TEST_PIDS"
MOCK
    chmod +x "$TEST_TMP/mock-bin/"*

    export CLONEHERO_GAME_EXE="$TEST_GAME_EXE"
    export CLONEHERO_PROC_ROOT="$TEST_PROC_ROOT"
    export CLONEHERO_PGREP_BIN="$TEST_TMP/mock-bin/pgrep"
    export CLONEHERO_GAMEMODED_BIN="$TEST_TMP/mock-bin/gamemoded"
    export CLONEHERO_SYSTEMD_INHIBIT_BIN="$TEST_TMP/mock-bin/systemd-inhibit"
    export CLONEHERO_SLEEP_BIN="$TEST_TMP/mock-bin/sleep"
    export CLONEHERO_POLL_INTERVAL=0
    export CLONEHERO_EXIT_GRACE=0
    unset TEST_FAIL_FIRST_REQUEST || true
}

add_process() {
    local pid="$1" executable="${2:-$TEST_GAME_EXE}"
    mkdir -p "$TEST_PROC_ROOT/$pid"
    ln -s "$executable" "$TEST_PROC_ROOT/$pid/exe"
}

run_once() { bash "$MONITOR" --once; }

[[ -f "$MONITOR" ]] || fail "monitor script does not exist yet: $MONITOR"

# A process with the right name but a different executable must not hold an inhibitor.
setup
other="$TEST_TMP/other-clonehero"
: > "$other"
add_process 101 "$other"
printf '101\n' > "$TEST_PIDS"
run_once
assert_eq "$(wc -l < "$TEST_INHIBIT_LOG" | tr -d ' ')" 0 "unrelated executable must not be monitored"

# A new game PID is registered once and one inhibitor spans the session.
setup
add_process 201
printf '201\n' > "$TEST_PIDS"
printf '\n' > "$TEST_SLEEP_STATES"
run_once
assert_eq "$(cat "$TEST_REQUESTS")" 201 "unregistered game PID must be requested"
assert_eq "$(wc -l < "$TEST_INHIBIT_LOG" | tr -d ' ')" 1 "one inhibitor must cover the session"

# A PID that is already registered must not receive the toggle request again.
setup
add_process 301
printf '301\n' > "$TEST_PIDS"
printf '301\n' > "$TEST_REGISTERED"
printf '\n' > "$TEST_SLEEP_STATES"
run_once
assert_eq "$(wc -l < "$TEST_REQUESTS" | tr -d ' ')" 0 "registered PID must not be toggled"

# Unity process replacement must not drop the inhibitor between PIDs.
setup
add_process 401
add_process 402
printf '401\n' > "$TEST_PIDS"
printf '\n402\n\n\n' > "$TEST_SLEEP_STATES"
run_once
assert_eq "$(cat "$TEST_REQUESTS" | tr '\n' ' ')" '401 402 ' "both process generations must be registered"
assert_eq "$(wc -l < "$TEST_INHIBIT_LOG" | tr -d ' ')" 1 "PID transition must keep one inhibitor"

# Failed registration is retried while the inhibitor remains active.
setup
add_process 501
printf '501\n' > "$TEST_PIDS"
printf '501\n\n\n' > "$TEST_SLEEP_STATES"
export TEST_FAIL_FIRST_REQUEST=1
run_once
assert_eq "$(wc -l < "$TEST_REQUESTS" | tr -d ' ')" 2 "failed GameMode registration must be retried"
assert_eq "$(wc -l < "$TEST_INHIBIT_LOG" | tr -d ' ')" 1 "failed registration must not release sleep inhibitor"

printf 'All Clone Hero session monitor tests passed.\n'
