# The website's metadata: the repository, read into two tables.
#
# site/extract.py does the reading - README.md for the prose, *.sql for the table list,
# update/run.sh's header for the cadence, queries/*.sql for the examples, site/tags.tsv for the
# tags. This loads what it emits.
#
# Never truncate a published table, and the reason is narrower than it first looks.
#
# TRUNCATE itself is safe: old_parts_lifetime is 86400 here, and a truncated part stays in object
# storage for a day - measured, 838 objects before and 837 after. What is not safe is what a
# truncate-then-reinsert leads to. The pre-truncate generation merges to nothing, and ClickHouse
# drops a ZERO-ROW part immediately; empty parts get no grace period at all. The writer logged
#
#   datasets.site_datasets: Will drop empty part all_2_2_2
#
# seconds before every reader started failing with
#
#   Code: 107. File store/.../all_2_2_1/data.bin does not exist
#
# because a reader's part list, refreshed on its own timer, still named a part that had been
# dropped out from under it.
#
# Without the truncate every key keeps a surviving row, so a merge never produces an empty part
# and the grace period does the job it was there to do.
#
# So the tables are ReplacingMergeTree keyed on what identifies a row, and a refresh simply
# inserts the current state with a newer loaded_at; same key, newer row, old one superseded. The
# handlers read FINAL.
#
# Superseding cannot express a deletion, though: a dataset removed from the repository kept its
# row, and the site went on listing it with no data (the bare `ssb`, retired 2026-11-20 in favour
# of ssb_sf1..1000, showed as unloaded). site_prune deletes exactly those keys, by ALTER DELETE
# and not by truncate, and that is safe for the reason above: every part holds a whole earlier
# snapshot, so removing the retired keys never leaves a part empty, and the part it rewrites
# becomes an outdated part with the full day's grace.
site_refresh() {
    local what="$1" table="$2" n sql
    n="$(python3 "$DATASET_DIR/extract.py" "$what" | wc -l)"
    [ "$n" -gt 0 ] || { warn "$what: extracted nothing; leaving $table alone"; return 1; }
    if [ "$what" = tables ]; then
        # The sizes are joined on here, from this server's own system.tables. The extract knows
        # the repository and nothing about how big anything is; the writer knows the sizes and
        # nothing about the repository. input() lets one statement have both.
        sql="INSERT INTO \`$DB\`.site_tables (dataset, name, attach_sql, rows, bytes, bytes_uncompressed)
             SELECT i.dataset, i.name, i.attach_sql,
                    ifNull(t.total_rows, 0), ifNull(t.total_bytes, 0),
                    ifNull(t.total_bytes_uncompressed, 0)
             FROM input('dataset String, name String, attach_sql String') AS i
             LEFT JOIN system.tables AS t ON t.database = '$DB' AND t.name = i.name
             FORMAT TSV"
    else
        sql="INSERT INTO \`$DB\`.\`$table\` ($(site_columns "$what")) FORMAT TSV"
    fi
    python3 "$DATASET_DIR/extract.py" "$what" | ch --query "$sql" \
        || { warn "$what: the insert failed"; return 1; }
    log "$table: $(printf "%'d" "$n") rows"
    site_prune "$what" "$table" "$n"
}

# site_prune <what> <table> <extracted rows>
# Deletes the rows whose key the repository no longer has. The key is the table's ORDER BY, which
# is also the leading columns of the extract; both sides are compared as one tab-joined string so
# that seq, a number, needs no type of its own. The extract is TSV, whose escaping is ClickHouse's
# string-literal escaping except for the quote, so each key becomes a literal by escaping that.
site_prune() {
    local what="$1" table="$2" n="$3" k cols keys cond stale
    case "$what" in
        datasets) k=1; cols="toString(name)" ;;
        queries)  k=3; cols="toString(dataset), toString(seq), toString(file)" ;;
        tables)   k=2; cols="toString(dataset), toString(name)" ;;
        *) return 0 ;;
    esac
    keys="$(python3 "$DATASET_DIR/extract.py" "$what" | python3 -c '
import sys
k = int(sys.argv[1])
print(",".join("'\''" + "\\t".join(l.rstrip("\n").split("\t")[:k]).replace("'\''", "\\'\''") + "'\''"
               for l in sys.stdin))' "$k")"
    [ -n "$keys" ] || return 0
    cond="concatWithSeparator('\t', $cols) NOT IN ($keys)"
    stale="$(ch_query "SELECT count() FROM \`$DB\`.\`$table\` FINAL WHERE $cond")"
    [ "$stale" -gt 0 ] || return 0
    # A broken extract must not empty the site: refuse anything that looks like most of it.
    [ "$stale" -lt "$n" ] || { warn "$table: $stale stale rows against $n current; not pruning"; return 1; }
    log "$table: deleting $stale rows the repository no longer has, of: $(ch_query "SELECT arrayStringConcat(arraySort(groupUniqArray(${cols%%,*})), ' ') FROM \`$DB\`.\`$table\` FINAL WHERE $cond")"
    ch --mutations_sync 2 --query "ALTER TABLE \`$DB\`.\`$table\` DELETE WHERE $cond" \
        || { warn "$table: the prune failed"; return 1; }
}

site_columns() {
    case "$1" in
        datasets) echo "name, title, summary, readme, tags, tables, update_mode, schedule, licence" ;;
        queries)  echo "dataset, seq, file, title, note, sql" ;;
        tables)   echo "dataset, name, attach_sql" ;;
        assets)   echo "path, content_type, body" ;;
    esac
}
