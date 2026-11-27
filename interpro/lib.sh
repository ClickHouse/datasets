# InterPro: protein families, domains and sites, and their matches to every UniProtKB protein,
# from https://ftp.ebi.ac.uk/pub/databases/interpro/current_release/
#
#   parquet/uniprotkb_matches_NNNNN.snappy.parquet   58 files, ~30 GB, 1.17 B rows -> interpro_matches
#   parquet/uniprotkb_matches_manifest.snappy.parquet  release number and each file's row count
#   entry.list, short_names.dat, ParentChildTreeFile.txt, interpro2go
#
# Licence: CC0 ("InterPro data ... are freely available under the CC0 licence", interpro/about).
# Releases every eight weeks. The match files are loaded one by one, each into its own staging
# table checked against the manifest's row count and moved in, so an interrupted load resumes at
# the next file. ftp.ebi.ac.uk is slow from this host (~1 MB/s a connection): hours.
# Not loaded: match_complete.xml (the same matches with more detail, 55 GB), the UniParc matches
# (411 GB) and sites.xml.

source "$REPO_ROOT/lib/bio/tools.sh"

IP_BASE="${IP_BASE:-https://ftp.ebi.ac.uk/pub/databases/interpro/current_release}"
IP_HTTP="http_connection_timeout = 60, http_receive_timeout = 600, http_max_tries = 20"

ip_small() {
    local s n src
    curl -fsS -A "$BIO_UA" "$IP_BASE/entry.list" -o "$WORK_DIR/entry.list" || die "no entry.list"
    curl -fsS -A "$BIO_UA" "$IP_BASE/short_names.dat" -o "$WORK_DIR/short_names.dat" || die "no short_names.dat"
    [ "$(head -1 "$WORK_DIR/entry.list")" = $'ENTRY_AC\tENTRY_TYPE\tENTRY_NAME' ] || die "entry.list has a new header"
    tail -n +2 "$WORK_DIR/entry.list" > "$WORK_DIR/entries.tsv"; src="$(grep -c . "$WORK_DIR/entries.tsv")"
    s="$(create_staging interpro_entries)"
    ch_insert_local "$s" "
        SELECT e.c1 AS accession, e.c2 AS type, e.c3 AS name, n.c2 AS short_name
        FROM file('$WORK_DIR/entries.tsv', TSVRaw, 'c1 String, c2 String, c3 String') AS e
        LEFT JOIN file('$WORK_DIR/short_names.dat', TSVRaw, 'c1 String, c2 String') AS n ON n.c1 = e.c1" || die "entries failed"
    n="$(table_rows "$s")"; [ "$n" = "$src" ] || die "interpro_entries: $n of $src"
    replace_from_staging interpro_entries "$s"

    # Depth is the number of leading "--" pairs; each line's parent is the nearest line above it
    # one level up, which only an ordered scan knows - done in awk.
    curl -fsS -A "$BIO_UA" "$IP_BASE/ParentChildTreeFile.txt" \
        | awk -F'::' '{ d = 0; s = $1; while (substr(s, 1, 2) == "--") { d++; s = substr(s, 3) }
                        id[d] = s; if (d > 0) print id[d-1] "\t" s "\t" d }' > "$WORK_DIR/tree.tsv" || die "no tree"
    src="$(grep -c . "$WORK_DIR/tree.tsv")"
    s="$(create_staging interpro_hierarchy)"
    ch_insert_local "$s" "SELECT c1 AS parent, c2 AS child, toUInt8(c3) AS depth FROM file('$WORK_DIR/tree.tsv', TSVRaw, 'c1 String, c2 String, c3 String')" || die "hierarchy failed"
    n="$(table_rows "$s")"; [ "$n" = "$src" ] || die "interpro_hierarchy: $n of $src"
    replace_from_staging interpro_hierarchy "$s"

    # interpro2go: "InterPro:IPR000003 Retinoid X receptor/HNF4 > GO:DNA binding ; GO:0003677"
    curl -fsS -A "$BIO_UA" "$IP_BASE/interpro2go" | grep -v '^!' > "$WORK_DIR/i2go.txt" || die "no interpro2go"
    src="$(grep -c . "$WORK_DIR/i2go.txt")"
    s="$(create_staging interpro_go)"
    ch_insert_local "$s" "
        SELECT extract(line, '^InterPro:(IPR[0-9]+)') AS interpro_accession,
               extract(line, '; (GO:[0-9]+)\\\\s*\$') AS go_id,
               trimBoth(extract(line, ' > GO:(.*) ; GO:[0-9]+\\\\s*\$')) AS go_name
        FROM file('$WORK_DIR/i2go.txt', LineAsString, 'line String')" || die "interpro2go failed"
    n="$(table_rows "$s")"; [ "$n" = "$src" ] || die "interpro_go: $n of $src"
    replace_from_staging interpro_go "$s"
    log "entries, hierarchy and GO mappings loaded"
}

ip_matches() {
    local manifest release f rows s n
    manifest="$(ch_query "SELECT release_number, file_name, file_rows FROM url('$IP_BASE/parquet/uniprotkb_matches_manifest.snappy.parquet', Parquet) ORDER BY file_index SETTINGS $IP_HTTP")" \
        || die "could not read the manifest"
    release="$(head -1 <<<"$manifest" | cut -f1)"
    [ "$(grep -c . <<<"$manifest")" -ge 40 ] || die "the manifest lists only $(grep -c . <<<"$manifest") files"
    if [ -n "$(ch_query "SELECT release FROM \`$DB\`.interpro_files FINAL WHERE release != '$release' LIMIT 1")" ]; then
        die "interpro_matches holds another release; loading $release needs the table emptied first (not automated)"
    fi
    # The ledger row is written after the append, so a run killed between the two leaves one file in
    # interpro_matches but not in interpro_files. The append only happens after the row count was
    # checked, so that file is complete: record it rather than load it twice. Files load one at a
    # time, so there is at most one; any other difference stops the load.
    local excess orphan
    excess="$(ch_query "SELECT toInt64((SELECT count() FROM \`$DB\`.interpro_matches)) - toInt64((SELECT sum(rows) FROM \`$DB\`.interpro_files FINAL WHERE release = '$release'))")"
    if [ "$excess" != 0 ]; then
        orphan="$(while IFS=$'\t' read -r _ f rows; do
                      [ "$(ch_query "SELECT count() FROM \`$DB\`.interpro_files FINAL WHERE release = '$release' AND file = '$f'")" = 0 ] || continue
                      echo "$f $rows"; break
                  done <<<"$manifest")"
        [ -n "$orphan" ] && [ "${orphan#* }" = "$excess" ] \
            || die "interpro_matches has $excess rows more than interpro_files accounts for, and the next file ($orphan) does not explain them"
        warn "${orphan% *} was appended by an interrupted run but not recorded; recording it"
        ch_query "INSERT INTO \`$DB\`.interpro_files VALUES ('$release', '${orphan% *}', $excess, now())"
    fi
    while IFS=$'\t' read -r _ f rows; do
        [ "$(ch_query "SELECT count() FROM \`$DB\`.interpro_files FINAL WHERE release = '$release' AND file = '$f'")" = 0 ] || continue
        s="$(create_staging interpro_matches "interpro_matches_stage")"
        log "$f: $rows rows"
        ch_query "
            INSERT INTO \`$DB\`.\`$s\`
            SELECT match_database, match_accession, ifNull(match_short_name, '') AS match_short_name,
                   ifNull(match_database_version, '') AS match_database_version,
                   ifNull(interpro_accession, '') AS interpro_accession, ifNull(interpro_short_name, '') AS interpro_short_name,
                   ifNull(interpro_type, '') AS interpro_type,
                   protein_accession, protein_short_name, protein_status = 'reviewed' AS reviewed,
                   toUInt32(protein_length) AS protein_length, ifNull(organism, '') AS organism,
                   toUInt32OrZero(taxonomy_id) AS tax_id,
                   toUInt32(location_start) AS location_start, toUInt32(location_end) AS location_end, location_fragments
            FROM url('$IP_BASE/parquet/$f', Parquet)
            SETTINGS $IP_HTTP, max_insert_threads = 1, min_insert_block_size_bytes = 268435456" || die "$f failed; run again to resume"
        n="$(table_rows "$s")"
        [ "$n" = "$rows" ] || die "$f: staged $n of the manifest's $rows rows"
        append_from_staging interpro_matches "$s"
        ch_query "INSERT INTO \`$DB\`.interpro_files VALUES ('$release', '$f', $rows, now())"
    done <<<"$manifest"
    log "done: InterPro $release, $(table_rows interpro_matches) matches"
}
