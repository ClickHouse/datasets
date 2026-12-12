#!/usr/bin/env bash
# Restarts the reader (the ClickHouse behind the website) when it stops answering the query the
# index page depends on. Run from cron every five minutes; see lib/cron.sh.
#
#   infra/reader/watchdog.sh            probe, restart if it fails twice
#   infra/reader/watchdog.sh --dry-run  probe and report, never restart
#
# Two failure modes need a restart today and nothing else fixes them:
#
#  - A table whose asynchronous load failed stays failed. On 2026-12-11 at 20:36, eight minutes
#    after a reader start, clickpy's writer removed mutation_4539.txt between the reader listing it
#    and reading it (Code 107, "was removed by the table that owns the directory while this table
#    was loading it"). The failed load job is cached: every later query that touches the table,
#    including `SELECT ... FROM system.tables` and even `DETACH TABLE`, rethrows the same Code 722
#    ASYNC_LOAD_WAIT_FAILED. The index page reads system.tables, so the whole site answered 500
#    for five hours. See docs/issue-readonly-table-load-failure-is-permanent.md.
#  - The refreshDataPartsOnce rollback self-deadlock (docs/issue-refresh-parts-rollback-self-deadlock.md):
#    the same query hangs forever while /ping stays green.
#
# The probe is therefore `sum(total_rows)` over system.tables under a timeout, which loads every
# table and takes every table's parts lock, plus the index page itself. A single failure is
# retried after a minute, so a transient error doesn't cause a restart. The script does not
# restart while a publish runs (a restart mid-publish attached 404 of 1200 tables), while the
# reader is still starting, or more than once per READER_WATCHDOG_MIN_INTERVAL seconds, so a
# race that repeats at every start cannot turn into a restart loop.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."

DRY_RUN=0; [ "${1:-}" = "--dry-run" ] && DRY_RUN=1
UNIT=datasets-reader
NATIVE_PORT="${READER_NATIVE_PORT:-9100}"
SITE_URL="${SITE_URL:-http://localhost:8223}"
STATE_DIR="${READER_WATCHDOG_STATE:-/home/ubuntu/work/reader-server/watchdog}"
MIN_INTERVAL="${READER_WATCHDOG_MIN_INTERVAL:-3600}"
STARTUP_GRACE="${READER_WATCHDOG_STARTUP_GRACE:-1800}"
PROBE_TIMEOUT="${READER_WATCHDOG_TIMEOUT:-120}"
mkdir -p "$STATE_DIR"
LOG="$STATE_DIR/watchdog.log"

say() { echo "$(date -u '+%F %T') $*" | tee -a "$LOG"; }

# Exits 0 when the reader answers both probes; prints the reason otherwise.
probe() {
    local out code
    # The binary, not `ch` or `clickhouse` from PATH (a shell function in interactive shells);
    # no writer credentials, which the reader rejects.
    out="$(env -u CLICKHOUSE_PASSWORD -u CLICKHOUSE_USER timeout "$PROBE_TIMEOUT" \
        /usr/local/bin/clickhouse client --port "$NATIVE_PORT" \
        -q "SELECT count(), sum(total_rows) FROM system.tables WHERE database = 'datasets'" 2>&1)"
    code=$?
    if [ "$code" -ne 0 ]; then
        [ "$code" -eq 124 ] && echo "system.tables probe timed out after ${PROBE_TIMEOUT}s" \
            || echo "system.tables probe failed: $(echo "$out" | grep -m1 -oE 'Code: [0-9]+\. DB::[A-Za-z]+: .{0,200}')"
        return 1
    fi
    code="$(curl -s -o /dev/null -m "$PROBE_TIMEOUT" -w '%{http_code}' "$SITE_URL/datasets")"
    if [ "$code" != 200 ]; then
        echo "index page returned HTTP $code"
        return 1
    fi
}

# Not while the reader is still coming up: async table loading makes system.tables slow, and a
# restart would only start the wait again.
if ! systemctl is-active -q "$UNIT"; then
    # Down entirely is Restart=on-failure's job (or a reboot's - see reader-reattach in the docs);
    # the watchdog only handles a server that is up but broken.
    say "unit $UNIT is not active; leaving it to systemd"
    exit 0
fi
started="$(systemctl show -P ActiveEnterTimestamp "$UNIT")"
age=$(( $(date +%s) - $(date -d "$started" +%s) ))
[ "$age" -lt "$STARTUP_GRACE" ] && exit 0

reason="$(probe)" && exit 0
sleep 60
reason="$(probe)" && { say "transient: $reason (passed on retry)"; exit 0; }

say "reader unhealthy: $reason"
[ "$DRY_RUN" = 1 ] && { say "dry run, not restarting"; exit 1; }

# The bracket keeps pgrep from matching this script's own command line.
if pgrep -f 'lib/[p]ublish.sh' >/dev/null; then
    say "a publish is running; not restarting"
    exit 1
fi
last="$(cat "$STATE_DIR/last-restart" 2>/dev/null || echo 0)"
if [ $(( $(date +%s) - last )) -lt "$MIN_INTERVAL" ]; then
    say "restarted $(( ($(date +%s) - last) / 60 )) min ago already; not restarting again"
    exit 1
fi

date +%s > "$STATE_DIR/last-restart"
say "restarting $UNIT"
sudo -n systemctl restart "$UNIT" || { say "systemctl restart failed"; exit 1; }
say "restart issued; the next run after ${STARTUP_GRACE}s checks the result"
