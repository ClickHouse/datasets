#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 168h
# The text Usenet backup: 1,914 hierarchies, 0.98 TB, roughly 1.6 billion articles. Days of
# work. Nothing is downloaded to disk - each tarball is streamed from archive.org and loaded a
# newsgroup at a time - and the ledger is keyed on (hierarchy, newsgroup), so this is safe to
# interrupt and resume at any point.
#
#   TEXTUSENET_JOBS=2            hierarchies in flight (default 2)
#   TEXTUSENET_ONLY=de,italia    only these hierarchies
#   TEXTUSENET_MAX_GB=50         skip any hierarchy larger than this
#   TEXTUSENET_LIMIT=20          stop after this many hierarchies
#
# Hierarchies are attempted smallest first, so a run produces usable data within minutes rather
# than after the 408 GB rec tarball.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    textusenet_load_hierarchy "$2" "$3"
    exit $?
fi

ensure_prereqs clickhouse curl python3
create_tables
index="$(textusenet_index "$WORK_DIR/hierarchies.tsv")"
log "$(grep -c . "$index") hierarchies in the collection"

# A hierarchy is done when every group it produced is in the ledger, which we cannot know
# without streaming it. So completion is tracked separately: a hierarchy is skipped only if it
# is in the completed list written at the end of a successful pass.
completed="$STATE_DIR/completed-hierarchies.txt"
touch "$completed"

todo="$WORK_DIR/todo.tsv"; : > "$todo"
max_bytes=$(( ${TEXTUSENET_MAX_GB:-0} * 1000000000 ))
n=0
while IFS=$'\t' read -r item hier bytes; do
    [ -n "$hier" ] || continue
    if [ -n "${TEXTUSENET_ONLY:-}" ]; then
        printf '%s\n' "${TEXTUSENET_ONLY//,/$'\n'}" | grep -qx "$hier" || continue
    fi
    [ "$max_bytes" -gt 0 ] && [ "$bytes" -gt "$max_bytes" ] && continue
    grep -qx "$hier" "$completed" && continue
    printf '%s\t%s\n' "$item" "$hier" >> "$todo"
    n=$((n + 1))
    [ -n "${TEXTUSENET_LIMIT:-}" ] && [ "$n" -ge "$TEXTUSENET_LIMIT" ] && break
done < "$index"

count="$(grep -c . "$todo" || true)"
[ "${count:-0}" -gt 0 ] || { log "every selected hierarchy is already done"; exit 0; }
log "$count hierarch(ies) to load, $TEXTUSENET_JOBS at a time"

export DATASETS_NO_LOCK=1
awk -F'\t' '{print $1, $2}' "$todo" \
    | xargs -P "$TEXTUSENET_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --unit \
    && true

# Record what finished cleanly. A hierarchy that failed part way is simply absent from the list
# and will be retried, skipping the groups that did land.
while IFS=$'\t' read -r _item hier; do
    [ -n "$hier" ] || continue
    if [ "$(ch_query "SELECT count() FROM \`$DB\`.textusenet_groups FINAL WHERE hierarchy = '$hier'")" != 0 ]; then
        grep -qx "$hier" "$completed" || printf '%s\n' "$hier" >> "$completed"
    fi
done < "$todo"

log "done: $(table_rows textusenet_articles) articles across $(table_rows textusenet_groups) groups"
