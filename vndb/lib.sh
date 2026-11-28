# VNDB: the visual novel database, from its nightly export.
#
# https://vndb.org/d14 - https://dl.vndb.org/dump/
#
# vndb-db-latest.tar.zst is the whole public database, 190 MB compressed and 1.2 GB unpacked: 51
# tables in PostgreSQL COPY format with a schema file. vndb-votes-latest.gz is the vote list as a
# separate file. Both are regenerated every morning around 08:00 UTC.
#
# A snapshot, not an increment, so every table is replaced whole. That is also what VNDB asks of
# anyone republishing it: users can withdraw their lists and votes from the export, and "if you
# republish any data contained in this dump, please make sure to synchronise regularly and remove
# data that is not present anymore" (README.txt in the export). A daily full replace does exactly
# that; an append would not.
#
# Licence: ODbL 1.0 for the database, DbCL for its contents, with two exceptions - vndb_anime is
# from the AniDB API and is CC BY-NC-SA 4.0, vndb_wikidata is CC0. All four texts are shipped here.

VNDB_DUMPS="${VNDB_DUMPS:-https://dl.vndb.org/dump}"

# Every table is vndb_<name> for a CREATE TABLE in the export's schema, except vndb_votes (the
# separate vote file) and vndb_snapshot (the ledger).

# vndb_fetch_and_unpack -> the unpacked export directory
vndb_fetch_and_unpack() {
    local tar="$WORK_DIR/vndb-db-latest.tar.zst" dir="$WORK_DIR/export"
    fetch "$VNDB_DUMPS/vndb-db-latest.tar.zst" "$tar" || die "could not download the export"
    rm -rf "$dir"; mkdir -p "$dir"
    tar -I zstd -xf "$tar" -C "$dir" || die "could not unpack the export"
    [ -s "$dir/TIMESTAMP" ] && [ -s "$dir/schema_plain.sql" ] && [ -d "$dir/db" ] \
        || die "the export is missing TIMESTAMP, schema_plain.sql or db/"
    printf '%s\n' "$dir"
}

# vndb_timestamp <export dir> -> '2026-11-28 08:00:26'
vndb_timestamp() {
    # The file says '2026-11-28 08:00:26+00'; the offset has always been +00, and is checked.
    local ts; ts="$(tr -d '\n' < "$1/TIMESTAMP")"
    [[ "$ts" =~ ^([0-9]{4}-[0-9]{2}-[0-9]{2}\ [0-9]{2}:[0-9]{2}:[0-9]{2})(\.[0-9]+)?\+00$ ]] \
        || die "unexpected TIMESTAMP: $ts"
    printf '%s\n' "${BASH_REMATCH[1]}"
}

# vndb_check_schema <export dir> - stop before loading anything if the export changed shape
vndb_check_schema() {
    local cols="$WORK_DIR/columns.tsv"
    ch_query "SELECT substring(table, 6), name, type FROM system.columns
              WHERE database = '$DB' AND startsWith(table, 'vndb_')
                AND table NOT IN ('vndb_votes', 'vndb_snapshot')
                AND NOT endsWith(table, '_staging')
              ORDER BY table, position" > "$cols"
    python3 "$DATASET_DIR/convert.py" check "$1/schema_plain.sql" "$cols" \
        || die "the export no longer matches the vndb_ tables; see the message above"
}

# vndb_load_tsv <table> <tsv> <rows> <sha1> <dump timestamp>
#
# Skips the swap when the content is byte-identical to the last load and the table still holds
# that many rows; records the ledger row either way. The ledger row comes after the swap, and a
# run that dies between the two just swaps the same content in again next time - a replace, not an
# append, so that costs time and nothing else.
vndb_load_tsv() {
    local t="$1" f="$2" want="$3" sha="$4" dump="$5" last staged n swapped=1
    last="$(ch_query "SELECT argMax(sha1, loaded_at) FROM \`$DB\`.vndb_snapshot WHERE table = '$t'")"
    if [ "${VNDB_FORCE:-0}" != 1 ] && [ "$last" = "$sha" ] && [ "$(table_rows "$t")" = "$want" ]; then
        swapped=0
        log "$t: unchanged since the last export, $(printf "%'d" "$want") rows"
    else
        staged="$(create_staging "$t")"
        if ! ch --max_insert_block_size=1048576 --min_insert_block_size_rows=1048576 \
                --query "INSERT INTO \`$DB\`.\`$staged\` FORMAT TSV" < "$f"; then
            ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\`"
            die "$t: the insert failed"
        fi
        n="$(table_rows "$staged")"
        if [ "$n" != "$want" ]; then
            ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\`"
            die "$t: inserted $n rows but the conversion wrote $want"
        fi
        replace_from_staging "$t" "$staged"
        log "$t: $(printf "%'d" "$n") rows"
    fi
    ch_query "INSERT INTO \`$DB\`.vndb_snapshot (dump, table, rows, sha1, swapped)
              VALUES ('$dump', '$t', $want, '$sha', $swapped)" < /dev/null
}

# vndb_votes_tsv <out tsv> -> "<rows>\t<sha1>"
#
# The vote file is "<vn> <user> <vote> <date>" separated by single spaces, with bare numbers for
# ids; written out with the prefixes every other table uses.
vndb_votes_tsv() {
    local out="$1" gz="$WORK_DIR/vndb-votes-latest.gz" rows sha
    fetch "$VNDB_DUMPS/vndb-votes-latest.gz" "$gz" || die "could not download the votes"
    gzip -dc "$gz" | awk 'BEGIN { OFS = "\t" }
        NF != 4 || $1 !~ /^[0-9]+$/ || $2 !~ /^[0-9]+$/ || $3 !~ /^[0-9]+$/ ||
        $4 !~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/ {
            print "malformed vote line " NR ": " $0 > "/dev/stderr"; exit 1 }
        { print "v" $1, "u" $2, $3, $4 }' > "$out" || die "could not convert the votes"
    rows="$(wc -l < "$out")"
    sha="$(sha1sum "$out" | cut -d' ' -f1)"
    printf '%s\t%s\n' "$rows" "$sha"
}

# vndb_run - list, fetch, check, convert, load, record.
vndb_run() {
    local dir dump out t rows sha n_tables
    dir="$(vndb_fetch_and_unpack)"
    dump="$(vndb_timestamp "$dir")"
    n_tables="$(( $(grep -c '^CREATE TABLE ' "$dir/schema_plain.sql") + 1 ))"   # + vndb_votes
    if [ "${VNDB_FORCE:-0}" != 1 ] && [ "$(ch_query "SELECT count() FROM \`$DB\`.vndb_snapshot FINAL
                                                     WHERE dump = '$dump'")" -ge "$n_tables" ]; then
        log "the export of $dump is already loaded; nothing to do"
        rm -rf "$dir"; return 0
    fi
    log "loading the export of $dump"
    vndb_check_schema "$dir"

    out="$WORK_DIR/tsv"; rm -rf "$out"
    python3 "$DATASET_DIR/convert.py" tsv "$dir/schema_plain.sql" "$dir/db" "$out" > "$WORK_DIR/counts.tsv" \
        || die "convert.py failed"
    rm -rf "$dir"
    [ "$(wc -l < "$WORK_DIR/counts.tsv")" = "$(( n_tables - 1 ))" ] || die "the conversion skipped tables"

    # The list on descriptor 3, not stdin: a client started inside the loop inherits stdin, and an
    # INSERT that finds data there reads it - the rest of the list, silently.
    while IFS=$'\t' read -r -u 3 t rows sha; do
        vndb_load_tsv "vndb_$t" "$out/$t.tsv" "$rows" "$sha" "$dump"
        rm -f "$out/$t.tsv"
    done 3< "$WORK_DIR/counts.tsv"

    vndb_votes_tsv "$out/votes.tsv" > "$WORK_DIR/votes.count" || die "could not convert the votes"
    IFS=$'\t' read -r rows sha < "$WORK_DIR/votes.count"
    vndb_load_tsv vndb_votes "$out/votes.tsv" "$rows" "$sha" "$dump"
    rm -rf "$out"
    log "done: the export of $dump, $(table_rows vndb_vn) visual novels"
}
