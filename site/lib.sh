# The website's metadata: the repository, read into two tables.
#
# site/extract.py does the reading - README.md for the prose, *.sql for the table list,
# update/run.sh's header for the cadence, queries/*.sql for the examples, site/tags.tsv for the
# tags. This loads what it emits.
#
# NEVER TRUNCATE A PUBLISHED TABLE. This used to clear each table and rewrite it, which is the
# obvious way to make the site match the repository and is wrong here: readers hold a part list
# that they refresh on a timer, and deleting the parts underneath one makes every query against
# it fail with
#
#   Code: 107. File store/.../all_2_2_1/data.bin does not exist
#
# until that reader next refreshes. Everything else in this collection only ever ADDS parts, and
# outdated ones linger for old_parts_lifetime so a reader mid-query still finds them. A TRUNCATE
# skips that grace entirely.
#
# So the tables are ReplacingMergeTree keyed on what identifies a row, and a refresh simply
# inserts the current state with a newer loaded_at; same key, newer row, old one superseded. The
# handlers read FINAL. The one thing this cannot express is a deletion - a dataset removed from
# the repository keeps its row - which is the price of not pulling the floor out from under a
# reader, and is visible in site_datasets.loaded_at.
site_refresh() {
    local what="$1" table="$2" n
    n="$(python3 "$DATASET_DIR/extract.py" "$what" | wc -l)"
    [ "$n" -gt 0 ] || { warn "$what: extracted nothing; leaving $table alone"; return 1; }
    python3 "$DATASET_DIR/extract.py" "$what" \
        | ch --query "INSERT INTO \`$DB\`.\`$table\` ($(site_columns "$what")) FORMAT TSV" \
        || { warn "$what: the insert failed"; return 1; }
    log "$table: $(printf "%'d" "$n") rows"
}

site_columns() {
    case "$1" in
        datasets) echo "name, title, summary, readme, tags, tables, update_mode, schedule, licence" ;;
        queries)  echo "dataset, seq, file, title, note, sql" ;;
        tables)   echo "dataset, name, attach_sql" ;;
        assets)   echo "path, content_type, body" ;;
    esac
}

# site_assets - the static files, read straight off disk into the table that serves them.
site_load_assets() {
    local f n ct
    # Not truncated either, and for the same reason - see site_refresh.

    for f in "$DATASET_DIR"/static/*; do
        [ -f "$f" ] || continue
        n="$(basename "$f")"
        case "$n" in
            *.css)  ct="text/css; charset=UTF-8" ;;
            *.js)   ct="application/javascript; charset=UTF-8" ;;
            *.html) ct="text/html; charset=UTF-8" ;;
            *)      ct="application/octet-stream" ;;
        esac
        # Through clickhouse local so the body is read as one value whatever is in it - the
        # templates contain tabs, newlines and quotes, and none of them are delimiters here.
        clickhouse local --query "SELECT '$n' AS path, '$ct' AS content_type,
                                         file('$f') AS body FORMAT Native" \
            | ch --query "INSERT INTO \`$DB\`.site_assets (path, content_type, body) FORMAT Native" \
            || { warn "$n: could not load"; return 1; }
    done
    log "site_assets: $(ch_query "SELECT count() FROM \`$DB\`.site_assets FINAL") file(s)"
}
