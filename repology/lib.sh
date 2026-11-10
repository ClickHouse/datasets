# Repology: package versions across 670 repositories, from the nightly database dump.
#
# https://dumps.repology.org/ - a complete `pg_dump` of Repology's PostgreSQL database, made
# every morning and kept for a week. 2.5 GB compressed, about 20 GB of SQL, which converts to
# 16 GB of TSV and loads in roughly twenty minutes.
#
# There is no incremental form of this source and no need for one: the dump is a snapshot of a
# database that Repology rebuilds hourly from the repositories themselves, and most of the
# history anyone would want is inside it already - `repology_project_releases`,
# `repology_repo_versions`, `repology_project_events` and the two history tables all carry
# their own timestamps. So every run replaces every table, and `repology_snapshot` records
# which dump each replacement came from.
#
# One request a day to a service run by one person. REPOLOGY_UA identifies us; do not remove it.

REPOLOGY_DUMPS="${REPOLOGY_DUMPS:-https://dumps.repology.org}"
REPOLOGY_UA="${REPOLOGY_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"

# The tables this dataset publishes, in load order: the small ones first, so that a run which
# dies half way through has left the reference tables consistent with each other.
REPOLOGY_TABLES=(
    repology_repositories
    repology_project_cpe
    repology_vulnerable_cpes
    repology_statistics_history
    repology_maintainers
    repology_problems
    repology_projects
    repology_version_events
    repology_packages
    repology_repository_history
    repology_links
    repology_project_releases
    repology_project_events
    repology_repo_versions
)

# repology_latest_dump -> the newest dated dump file name, e.g.
# repology-database-dump-2026-11-10T04:00:00Z.pg17.11.sql.zst
#
# The dated name rather than -latest: it says which morning the data is from, which is what
# goes in the ledger, and it lets a resumed download continue against the same object. The
# PostgreSQL version is part of the name and changes without warning, so it is matched, not
# assumed.
repology_latest_dump() {
    local html
    html="$(curl -fsS --max-time 180 -A "$REPOLOGY_UA" "$REPOLOGY_DUMPS/")" \
        || die "could not list $REPOLOGY_DUMPS/"
    grep -oE 'repology-database-dump-[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]+Z\.[^"<]+\.sql\.zst' <<<"$html" \
        | sort -u | tail -n1
}

# repology_generated <dump name> -> '2026-11-10 04:00:00'
repology_generated() {
    sed -E 's/^repology-database-dump-([0-9-]+)T([0-9:]+)Z\..*$/\1 \2/' <<<"$1"
}

# repology_loaded <dump name> -> 0 if every table of that dump is already in
repology_loaded() {
    [ "$(ch_query "SELECT count() FROM \`$DB\`.repology_snapshot FINAL WHERE dump = '$1'")" \
      -ge "${#REPOLOGY_TABLES[@]}" ]
}

# repology_table_loaded <dump name> <table> -> 0 if the ledger says it is in and the table agrees
#
# The loader takes an hour against object storage, and a run that dies on the twelfth table
# should not redo the first eleven. The ledger row is written after the swap, so its presence
# means the table is complete; the count is checked against the table as well, because a ledger
# row with no data behind it is exactly the state a half-finished swap would leave.
repology_table_loaded() {
    local want have
    want="$(ch_query "SELECT rows FROM \`$DB\`.repology_snapshot FINAL
                      WHERE dump = '$1' AND table = '$2'")"
    [ -n "$want" ] || return 1
    have="$(table_rows "$2")"
    [ "$want" = "$have" ]
}

# repology_fetch <dump name> -> the local path
#
# Resumable, because 2.5 GB at the 5 MB/s this host gets from the dump server is eight minutes
# and a retry should not start again. A dump that is already complete is not re-fetched: the
# file name is unique to the morning it was made, so the bytes cannot have changed.
repology_fetch() {
    local name="$1" path="$WORK_DIR/$name" want
    want="$(curl -fsSI --max-time 120 -A "$REPOLOGY_UA" "$REPOLOGY_DUMPS/$name" \
            | tr -d '\r' | sed -nE 's/^[Cc]ontent-[Ll]ength: *([0-9]+)$/\1/p' | tail -n1)"
    [ -n "$want" ] || die "$name: the server did not say how big it is"
    if [ -f "$path" ] && [ "$(stat -c %s "$path")" = "$want" ]; then
        log "$name: already downloaded, $(numfmt --to=iec "$want")"
        printf '%s\n' "$path"; return 0
    fi
    log "fetching $name ($(numfmt --to=iec "$want"))"
    curl -fsS --max-time 7200 --retry 5 --retry-delay 30 -C - -A "$REPOLOGY_UA" \
         -o "$path" "$REPOLOGY_DUMPS/$name" \
        || die "$name: download failed"
    [ "$(stat -c %s "$path")" = "$want" ] \
        || die "$name: got $(stat -c %s "$path") bytes, expected $want"
    printf '%s\n' "$path"
}

# repology_convert <dump path> <outdir> -> prints "<table> <rows>" per line
repology_convert() {
    local dump="$1" out="$2"
    rm -rf "$out"; mkdir -p "$out"
    log "converting the dump - one pass, fourteen tables"
    python3 "$DATASET_DIR/convert.py" "$dump" "$out" > "$out/counts.tsv" \
        || die "convert.py failed"
    # Every table, or the dump changed shape under us and the load would be silently partial.
    local t
    for t in "${REPOLOGY_TABLES[@]}"; do
        grep -qE "^$t\b" "$out/counts.tsv" || die "the conversion produced no $t"
    done
    cat "$out/counts.tsv"
}

# repology_load_table <table> <tsv> - replaces the table through a staging table
#
# replace_from_staging rather than an append: this is a snapshot, and yesterday's rows are not
# a prefix of today's. A row that Repology deleted - a project nobody packages any more, a link
# with no referrers left - has to leave here too, or the table grows without bound and stops
# agreeing with the counts the same dump reports in repology_repositories.
repology_load_table() {
    local t="$1" f="$2" staged n
    staged="$(create_staging "$t")"
    if ! ch --max_insert_block_size=1048576 --min_insert_block_size_rows=1048576 \
            --query "INSERT INTO \`$DB\`.\`$staged\` FORMAT TSV" < "$f"; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\`"
        die "$t: the insert failed"
    fi
    n="$(ch_query "SELECT count() FROM \`$DB\`.\`$staged\`")"
    # The copy mode: REPLACE PARTITION is atomic, and these tables are narrow enough that
    # cloning one compacted part is tens of CopyObject calls rather than thousands. A reader
    # holding the table attached never sees it empty.
    replace_from_staging "$t" "$staged"
    log "$t: $(printf "%'d" "$n") rows"
    printf '%s\n' "$n"
}

# repology_run - the whole thing: list, fetch, convert, load, record.
repology_run() {
    local name path out generated n want table
    name="$(repology_latest_dump)"
    [ -n "$name" ] || die "no dump on $REPOLOGY_DUMPS/ matched the expected name"
    generated="$(repology_generated "$name")"
    if [ "${REPOLOGY_FORCE:-0}" != 1 ] && repology_loaded "$name"; then
        log "$name is already loaded; nothing to do"
        return 0
    fi
    log "loading $name, generated $generated"

    path="$(repology_fetch "$name")"
    out="$WORK_DIR/tsv"
    repology_convert "$path" "$out" >/dev/null

    for table in "${REPOLOGY_TABLES[@]}"; do
        want="$(awk -v t="$table" '$1 == t { print $2 }' "$out/counts.tsv")"
        if [ "${REPOLOGY_FORCE:-0}" != 1 ] && repology_table_loaded "$name" "$table"; then
            log "$table: already loaded from this dump"
            rm -f "$out/$table.tsv"
            continue
        fi
        n="$(repology_load_table "$table" "$out/$table.tsv" | tail -n1)"
        [ "$n" = "$want" ] \
            || die "$table: loaded $n rows but the conversion wrote $want"
        ch_query "INSERT INTO \`$DB\`.repology_snapshot (dump, generated, table, rows)
                  VALUES ('$name', '$generated', '$table', $n)"
        # 16 GB of TSV; reclaim each one as soon as it is in rather than at the end.
        rm -f "$out/$table.tsv"
    done

    rm -rf "$out"
    # Keep the dump itself: a re-run on the same morning then costs no bandwidth. The next
    # morning's run removes it, because the name will have changed.
    find "$WORK_DIR" -maxdepth 1 -name 'repology-database-dump-*.sql.zst' ! -name "$name" -delete
    log "done: $name"
}
