#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 120h
# The whole OpenAlex snapshot: 586 million records, 800 GB of Parquet, 3,000-odd files. Safe to
# interrupt - the ledger records every (file, table) pair and a failed insert drops its own parts.
#
#   OPENALEX_JOBS=4                   files in flight (default 4)
#   OPENALEX_ENTITIES="topics works"  only these, in this order
#   OPENALEX_ONLY=openalex_works      only this target table
#
# Small entities first, works last. works is 93% of the bytes, so loading the reference tables
# ahead of it means the join targets exist while the big one is still arriving - and it gets the
# cheap failures out of the way before committing to the expensive pass.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    # entity, target, select function, key, updated_date, bytes, records
    oa_load_file "$2" "$3" "$4" "$5" "$6" "$7" "$8"
    exit $?
fi

ensure_prereqs clickhouse curl python3
create_tables

release="$(oa_release)"
log "release $release"

# What the ledger already has, for this release. A new release re-reads everything: see
# update/run.sh for why a snapshot cannot be diffed.
done_f="$WORK_DIR/loaded.txt"
ch_query "SELECT target || ' ' || file FROM \`$DB\`.openalex_files FINAL
          WHERE snapshot_date = toDate('$release')" 2>/dev/null | sort -u > "$done_f" || : > "$done_f"

todo="$WORK_DIR/todo.tsv"; : > "$todo"
for entity in $OPENALEX_ENTITIES; do
    n=0
    while IFS=':' read -r target fn; do
        [ -n "$target" ] || continue
        [ -z "${OPENALEX_ONLY:-}" ] || [ "$target" = "$OPENALEX_ONLY" ] || continue
        while IFS=$'\t' read -r key day bytes records; do
            [ -n "$key" ] || continue
            grep -qxF "$target $key" "$done_f" && continue
            printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$entity" "$target" "$fn" "$key" "$day" "$bytes" "$records" >> "$todo"
            n=$((n + 1))
        done < <(oa_files "$entity")
    done < <(oa_targets "$entity")
    [ "$n" = 0 ] || log "$entity: $n file-table pair(s) to load"
done

n="$(wc -l < "$todo")"
[ "$n" -gt 0 ] || { log "every file of release $release is already loaded"; exit 0; }

export DATASETS_NO_LOCK=1
log "$n file-table pair(s), $OPENALEX_JOBS at a time"
# -L1 with tab-separated fields: xargs splits on whitespace, which is why no field here may contain
# one. Keys, table names and dates do not.
tr '\t' ' ' < "$todo" | xargs -P "$OPENALEX_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --unit
log "done: $(table_rows openalex_works) works, $(table_rows openalex_references) references"
