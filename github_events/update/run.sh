#!/usr/bin/env bash
# runner: inline
# mode: daemon
# Keeps github_events current from both ends: the firehose continuously, the hourly archive
# behind it.
#
# One daemon, two jobs, because they run at completely different rates and neither may block the
# other. The collector polls GitHub every second or so and must never pause; an archive pass
# downloads and inserts an hourly file and takes minutes. So the collector is a child process
# that runs uninterrupted, and this script - the parent - does an archive pass between naps and
# restarts the child if it ever dies.
#
# Needs a token to be useful. Unauthenticated the events API allows 60 requests an hour, which is
# one a minute against a 300-event buffer - a few percent of the stream. Put one or more tokens
# in GITHUB_TOKENS (comma or space separated) in config.env. Without one the collector still runs
# and still inserts, and says plainly in the log and in github_events_firehose.authenticated that
# it is not keeping up.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3 aws wget curl
create_tables
# Before the collector starts, so its first insert already filters against the deletion lists.
# Each archive pass syncs them again, so a list change reaches a running daemon within one nap.
# A subshell, because a malformed entry must not take the collector down with it: the tables
# still hold every entry that was valid before, and the filter goes on applying those.
( ghe_sync_deletions ) || warn "the deletion lists could not be synced; filtering with what the tables already hold"
cd "$WORK_DIR"

# The three things the collector needs from bash: how to insert events, how to record its own
# health, and how to find what is already in the table so a restart does not re-insert.
ghe_firehose_insert "$WORK_DIR/insert.sh"
ghe_firehose_stats  "$WORK_DIR/stats.sh"
cat > "$WORK_DIR/seed.sh" <<SEED
#!/usr/bin/env bash
source "$REPO_ROOT/lib/common.sh"
load_config
ch_query "SELECT toString(id) FROM \\\`\$DB\\\`.github_events
          WHERE source = 'firehose' AND file_time >= now() - INTERVAL 3 HOUR AND id > 0
          FORMAT TSV"
SEED
chmod +x "$WORK_DIR/seed.sh"
export GHE_INSERT="$WORK_DIR/insert.sh" GHE_STATS="$WORK_DIR/stats.sh" GHE_SEED="$WORK_DIR/seed.sh"

collector=0
start_collector() {
    python3 "$DATASET_DIR/collect.py" &
    collector=$!
    log "collector started (pid $collector, $([ -n "${GITHUB_TOKENS:-}" ] && echo authenticated || echo UNAUTHENTICATED))"
}
# The NAP has to be killable, which a bare `sleep` is not. lib/common.sh holds the dataset lock
# on an open descriptor and flock follows the descriptor, not the process - so every child
# inherits the lock and keeps it alive. Kill this script during a plain `sleep 1800` and the
# sleep is reparented to init, still holding the lock, and every restart for the next half hour
# dies with "another instance of github_events/write is running". Backgrounding the sleep and
# waiting on it gives the trap something to kill.
napper=0
trap 'kill "$collector" "$napper" 2>/dev/null || true' EXIT
start_collector

while :; do
    kill -0 "$collector" 2>/dev/null || { warn "the collector died; restarting it"; start_collector; }
    ghe_archive_catchup || warn "the archive pass failed; trying again next time round"
    sleep "${GHE_ARCHIVE_INTERVAL:-1800}" & napper=$!
    wait "$napper" 2>/dev/null || true
done
