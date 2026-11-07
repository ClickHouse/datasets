#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 72h
# Two ways in, both landing on the same JSONL-per-work format:
#
#   CROSSREF_DATA_FILE=<dir>   a directory of the annual public data file's *.jsonl.gz shards. This is
#                              the whole corpus - 186 M works, 197 GB across 33,402 shards - and the
#                              way Crossref asks bulk consumers to take it. See the README for how to
#                              get it; it is a BitTorrent or a requester-pays S3 download, so it is
#                              fetched out of band rather than by this script.
#
#   otherwise                  the REST API, by publication month, bounded by CROSSREF_FROM and
#                              CROSSREF_UNTIL (default: works published in 2024).
#
# Both are resumable: the tables are ReplacingMergeTree on `indexed`, so reloading a shard or a month
# costs time and nothing else.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

load_one() {   # load_one <file>, then forget it: the shards do not all fit at once
    log "loading $(basename "$1")"
    crossref_load crossref_works crossref_references "$1"
}

if [ -n "${CROSSREF_DATA_FILE:-}" ]; then
    mapfile -t shards < <(find "$CROSSREF_DATA_FILE" -name '*.jsonl.gz' | sort -V)
    log "public data file: ${#shards[@]} shards from $CROSSREF_DATA_FILE"
    i=0
    for f in "${shards[@]}"; do
        load_one "$f"
        i=$((i + 1))
        [ $((i % 200)) != 0 ] || log "$i/${#shards[@]} shards, $(table_rows crossref_works) works"
    done
else
    # The REST API path is a fallback and covers only what is asked for, so it is not a way
    # to hold the whole corpus - CROSSREF_DATA_FILE above is. These dates are a default for a
    # spot load, not for the dataset: a crossref_works built only from them is a slice of
    # Crossref and the README says so.
    from="${CROSSREF_FROM:-2024-01-01}"
    until="${CROSSREF_UNTIL:-2024-12-31}"
    log "REST API: works published $from .. $until"
    python3 "$DATASET_DIR/populate/crossref_fetch.py" "$WORK_DIR/json" "$from" "$until" \
        --field pub --jobs "${CROSSREF_JOBS:-8}"
    for f in "$WORK_DIR"/json/*.jsonl; do load_one "$f"; done
fi

log "done: $(table_rows crossref_works) works, $(table_rows crossref_references) references"
