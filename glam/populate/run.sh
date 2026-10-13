#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 72h
# Every Glean metric of both products against all three channels - about 46,000 questions, most
# of which GLAM answers with nothing. Safe to interrupt: glam_requests remembers every answer,
# empty ones included, so a rerun asks only what is left.
#
#   GLAM_JOBS=4        batches in flight (default 4)
#   GLAM_BATCH=100     metrics per batch
#   GLAM_ONLY=fog      only this product
#   GLAM_LIMIT=5       stop after this many batches
#
# Four at a time, deliberately. This is Mozilla's public service with no quota and no API key,
# and the whole job is a few hours at four. Being able to go faster is not a reason to.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    glam_load_batch "$2" "$3" "$4" "$5" "$6"
    exit $?
fi

ensure_prereqs clickhouse python3 curl
create_tables

units=()
for spec in $GLAM_PRODUCTS; do
    product="${spec%%:*}"
    [ -z "${GLAM_ONLY:-}" ] || [ "$product" = "$GLAM_ONLY" ] || continue
    all="$WORK_DIR/all-$product.txt"
    [ -s "$all" ] || glam_metrics_for "$product" > "$all"
    for channel in $GLAM_CHANNELS; do
        # Ask only about metrics this product/channel has no answer recorded for.
        todo="$WORK_DIR/todo-$product-$channel.txt"
        ch_query "SELECT metric FROM \`$DB\`.glam_requests FINAL WHERE product='$product' AND channel='$channel'" \
            2>/dev/null | sort -u > "$WORK_DIR/done.txt" || : > "$WORK_DIR/done.txt"
        comm -23 "$all" "$WORK_DIR/done.txt" > "$todo"
        n=$(wc -l < "$todo")
        log "$product/$channel: $n metrics to ask about ($(wc -l < "$all") known, $(wc -l < "$WORK_DIR/done.txt") already answered)"
        i=1
        while [ "$i" -le "$n" ]; do
            units+=("$product $channel $todo $i $GLAM_BATCH")
            i=$((i + GLAM_BATCH))
        done
    done
done
[ ${#units[@]} -gt 0 ] || { log "every metric has been asked about"; exit 0; }
[ -z "${GLAM_LIMIT:-}" ] || units=("${units[@]:0:$GLAM_LIMIT}")

export DATASETS_NO_LOCK=1
jobs="${GLAM_JOBS:-4}"
log "${#units[@]} batches of $GLAM_BATCH metrics, $jobs at a time"
printf '%s\n' "${units[@]}" | xargs -P "$jobs" -L1 "$DATASET_DIR/populate/run.sh" --unit
log "done: $(table_rows glam_metrics) rows from $(ch_query "SELECT countIf(rows_loaded > 0) FROM \`$DB\`.glam_requests FINAL") metrics with data"
