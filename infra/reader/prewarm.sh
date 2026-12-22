#!/usr/bin/env bash
# Reads a few rows of every table, so that the first visitor of a table does not wait for it.
#
#   ssh -p 222 ubuntu@<host> 'bash -s' < infra/reader/prewarm.sh
#
# The database is attached with `lazy_load_tables`: a table loads its list of parts from object
# storage when a query first touches it, which takes seconds, more the farther the bucket is.
# `SELECT * ... LIMIT 10` loads it, and brings the marks and the first blocks of every column into
# the filesystem cache - the same data that `view` on the website reads first.
#
# A table stays loaded until the server restarts or the table is attached again, so run it after
# either. It is safe to repeat: a warm table takes milliseconds. A table that fails or takes over
# TIMEOUT seconds is reported and skipped.
#
#   CLICKHOUSE    the binary (clickhouse)
#   CLIENT_ARGS   its connection arguments, split on spaces
#   JOBS          tables at a time (8)
#   TIMEOUT       seconds for one table (300)
set -euo pipefail

export CLICKHOUSE=${CLICKHOUSE:-clickhouse} CLIENT_ARGS=${CLIENT_ARGS:-} TIMEOUT=${TIMEOUT:-300}
JOBS=${JOBS:-8}

warm() {
  local error
  # Small blocks, because a row may be megabytes.
  if ! error=$("$CLICKHOUSE" client $CLIENT_ARGS --max_execution_time "$TIMEOUT" --max_threads 2 \
        --max_block_size 10 --param_t "$1" \
        -q 'SELECT * FROM datasets.{t:Identifier} LIMIT 10 FORMAT Null' 2>&1 </dev/null); then
    echo "failed: $1: ${error:0:200}"
  fi
}
export -f warm

# stdin is closed: with `bash -s` it is this script, and a client would read the rest of it.
tables=$("$CLICKHOUSE" client $CLIENT_ARGS \
  -q "SELECT name FROM system.tables WHERE database = 'datasets' ORDER BY rand()" </dev/null)
[ -n "$tables" ] || { echo "prewarm: no tables in the database datasets" >&2; exit 1; }

start=$SECONDS
failures=$(xargs -P "$JOBS" -I{} bash -c 'warm "$1"' _ {} <<<"$tables")
[ -z "$failures" ] || echo "$failures"
echo "prewarm: $(wc -l <<<"$tables") tables in $((SECONDS - start)) s, $(grep -c '^failed: ' <<<"$failures" || true) failed"
