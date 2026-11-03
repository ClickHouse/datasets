# The website's metadata: the repository, read into two tables.
#
# site/extract.py does the reading - README.md for the prose, *.sql for the table list,
# update/run.sh's header for the cadence, queries/*.sql for the examples, site/tags.tsv for the
# tags. This loads what it emits.
#
# IT IS A FULL REFRESH, not an append. A dataset renamed or removed must disappear from the site,
# and ReplacingMergeTree only ever replaces a key it sees again - so the tables are truncated and
# rewritten rather than merged into. They are small enough (137 rows and 1,227) that this costs
# nothing and is the only way the site cannot drift from the repository.
site_refresh() {
    local what="$1" table="$2" n
    n="$(python3 "$DATASET_DIR/extract.py" "$what" | wc -l)"
    [ "$n" -gt 0 ] || { warn "$what: extracted nothing; leaving $table alone"; return 1; }
    ch_query "TRUNCATE TABLE \`$DB\`.\`$table\`" >/dev/null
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
    ch_query "TRUNCATE TABLE \`$DB\`.site_assets" >/dev/null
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
    log "site_assets: $(ch_query "SELECT count() FROM \`$DB\`.site_assets") file(s)"
}
