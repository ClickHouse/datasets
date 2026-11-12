#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 168h
# The text Usenet backup: 1,914 hierarchies, 0.98 TB. Days of work, safe to interrupt.
#
# Each tarball is downloaded, size-checked against archive.org's metadata, parsed into
# fixed-size TSV batches and staged; the hierarchy is moved into the table and recorded in the
# ledger in one step at the end. Peak disk is the tarball plus two batches - the largest
# hierarchy, rec at 408 GB, needs about 412 GB rather than the 1.3 TB a whole-hierarchy
# intermediate would have wanted. A hierarchy that is interrupted resumes from its checkpoint
# at the tar member it had reached, re-reading the stream but re-inserting nothing.
#
#   TEXTUSENET_JOBS=2            hierarchies in flight (default 2)
#   TEXTUSENET_ONLY=de,italia    only these hierarchies
#   TEXTUSENET_MAX_GB=50         skip any hierarchy larger than this
#   TEXTUSENET_LIMIT=20          stop after this many hierarchies
#   TEXTUSENET_BATCH_MB=2048     TSV per batch; two can exist at once
#
# Hierarchies are attempted smallest first, so a run produces usable data within minutes rather
# than after the 408 GB rec tarball. Each one checks for the free space it needs before starting
# and skips itself if the disk cannot hold it.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    textusenet_load_hierarchy "$2" "$3"
    exit $?
fi

ensure_prereqs clickhouse curl wget python3 aria2 pigz
create_tables
index="$(textusenet_index "$WORK_DIR/hierarchies.tsv")"
log "$(grep -c . "$index") hierarchies in the collection"

# A hierarchy in the ledger is complete, because a hierarchy is loaded all at once or not at
# all - so the ledger is the skip list and this file is only a fast path that avoids asking the
# database 1,914 times at the start of every run.
completed="$STATE_DIR/completed-hierarchies.txt"
touch "$completed"

todo="$WORK_DIR/todo.tsv"; : > "$todo"
max_bytes=$(( ${TEXTUSENET_MAX_GB:-0} * 1000000000 ))
n=0
while IFS=$'\t' read -r item hier bytes; do
    [ -n "$hier" ] || continue
    if [ -n "${TEXTUSENET_ONLY:-}" ]; then
        # A `case`, not `printf | grep -qx`: under pipefail that pipeline reports 141 rather than 0
        # whenever grep matches early enough to SIGPIPE the printf, so the test inverts itself on
        # a long list. Harmless here while TEXTUSENET_ONLY is short, wrong the day it is not.
        case ",${TEXTUSENET_ONLY}," in *",$hier,"*) ;; *) continue ;; esac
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

# Record what finished cleanly. A hierarchy that failed part way has no ledger rows at all - its
# work is in a staging table and a checkpoint - so it stays off this list and resumes next run.
while IFS=$'\t' read -r _item hier; do
    [ -n "$hier" ] || continue
    if [ "$(ch_query "SELECT count() FROM \`$DB\`.textusenet_groups FINAL WHERE hierarchy = '$hier'")" != 0 ]; then
        grep -qx "$hier" "$completed" || printf '%s\n' "$hier" >> "$completed"
    fi
done < "$todo"

log "done: $(table_rows textusenet_articles) articles across $(table_rows textusenet_groups) groups"
