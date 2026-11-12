#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# Every day-partition of every RUM Archive feed, oldest first. About 3.1 billion rows across six
# upstream tables and ~1,800 day-partitions. Safe to interrupt: rum_archive_days remembers what
# landed, and the GCS staging copy of each day is deleted as soon as it is read.
#
#   RUM_JOBS=6          days to work on at once (default 6)
#   RUM_ONLY=akamai     only these feeds, comma separated
#   RUM_DAYS=30         stop after this many day-partitions
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    rum_load_day "$2" "$3" "$4" "$5" "$6" "$7"
    exit $?
fi

require_config BQ_SA_KEY_FILE BQ_BILLING_PROJECT GCS_STAGING_BUCKET
ensure_prereqs clickhouse python3
create_tables

mapfile -t loaded < <(ch_query "SELECT feed || ' ' || formatDateTime(day, '%Y%m%d') FROM \`$DB\`.rum_archive_days FINAL" 2>/dev/null)
# A set lookup, not `printf ... | grep -qx`. Under `set -o pipefail` that pipeline is a trap:
# grep -q exits on the first match, printf is killed by SIGPIPE as soon as the list is bigger
# than the 64 KB pipe buffer, and the pipeline's status becomes 141 - so the test reads as
# false exactly when it is true, and only once the list grows past a page. rum_archive had
# 3,682 entries and therefore re-loaded its entire five-year history every night since
# 2026-10-12, twelve times over, 22.5 billion rows where 2.1 billion was the answer.
declare -A have=()
for k in ${loaded[@]+"${loaded[@]}"}; do have["$k"]=1; done
todo=()
for spec in $RUM_FEEDS; do
    IFS=: read -r feed proj tbl target <<<"$spec"
    [ -z "${RUM_ONLY:-}" ] || grep -q "\b$feed\b" <<<"${RUM_ONLY//,/ }" || continue
    n=0
    while read -r day rows; do
        [ -n "$day" ] || continue
        [ -z "${have["$feed $day"]:-}" ] || continue
        todo+=("$feed $proj $tbl $target $day $rows"); n=$((n+1))
    done < <(rum_partitions "$proj" "$tbl")
    log "$feed: $n day-partitions to load"
done
[ ${#todo[@]} -gt 0 ] || { log "every day is already loaded"; exit 0; }
[ -z "${RUM_DAYS:-}" ] || todo=("${todo[@]:0:$RUM_DAYS}")

# The workers inherit this write lock's descriptor; flock follows the descriptor, so a worker that
# took it again would find it held by its own parent.
export DATASETS_NO_LOCK=1
jobs="${RUM_JOBS:-6}"
log "${#todo[@]} day-partitions to load, $jobs at a time"
printf '%s\n' "${todo[@]}" | xargs -P "$jobs" -L1 "$DATASET_DIR/populate/run.sh" --unit
log "done: $(table_rows rum_archive_page_loads) page-load rows, $(table_rows rum_archive_resources) resource rows"
