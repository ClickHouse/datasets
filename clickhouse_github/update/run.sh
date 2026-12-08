#!/usr/bin/env bash
# runner: inline
# mode: daemon
# Keeps clickhouse_github current. Every CLICKHOUSE_GITHUB_PASS_SECONDS (default 600):
#   1. copies new webhook deliveries from the Worker's R2 bucket into clickhouse_github_webhooks,
#      turns those the API cannot reproduce into events, and lists the threads they touched;
#   2. runs one incremental pass of the crawler: the threads webhooks named, everything search
#      finds changed since the last pass, a daily re-read of recently active threads (reactions
#      have no webhook), and per repository the daily small lists and the weekly backstop;
#   3. reads the profiles not read for a week;
#   4. reconciles: comments and reactions a complete re-read no longer has are marked deleted.
#
# Waits for the backfill: until populate has finished at least once there is nothing for an
# incremental pass to build on, and both write the same tables. (They also share the dataset's
# lock, so cron cannot start this while populate runs.)
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse python3
pip_install cryptography
source "$DATASET_DIR/lib.sh"
create_tables

if [ -z "$(python3 - "$CHG_STATE" <<'EOF'
import json, sqlite3, sys
try:
    r = sqlite3.connect(sys.argv[1]).execute("SELECT v FROM kv WHERE k = 'search_watermark'").fetchone()
    print(json.loads(r[0]) if r else "")
except Exception:
    print("")
EOF
)" ]; then
    log "no backfill yet (run populate first); exiting"
    exit 0
fi

pass_seconds="${CLICKHOUSE_GITHUB_PASS_SECONDS:-600}"
stop=0
trap 'stop=1' TERM INT
while [ "$stop" = 0 ]; do
    started=$(date +%s)
    chg_insert_ready || true
    chg_ingest_webhooks || warn "webhook ingestion failed; the threads it would name wait for the next pass"
    CHG_DIRTY="$WORK_DIR/dirty.tsv" chg_collect crawl || warn "crawl pass failed"
    rm -f "$WORK_DIR/dirty.tsv"
    chg_collect users || warn "profile pass failed"
    chg_reconcile || warn "reconcile failed"
    rest=$(( pass_seconds - ($(date +%s) - started) ))
    [ "$rest" -le 0 ] || { sleep "$rest" & wait $! || true; }
done
