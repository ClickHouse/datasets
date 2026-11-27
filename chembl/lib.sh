# ChEMBL: the bioactivity database of drug-like molecules - compounds, targets, assays, measured
# activities, drugs and their mechanisms and indications - every table of the release, copied from
# the SQLite distribution at https://ftp.ebi.ac.uk/pub/databases/chembl/ChEMBLdb/latest/.
#
# Licence: Creative Commons Attribution-ShareAlike 3.0 Unported (the release's LICENSE file). It
# allows commercial use; derivative databases must be shared alike, which is why these tables are
# offered under the same licence.
#
# The tarball is downloaded and unpacked locally (5.4 GB -> ~28 GB) because sqlite() needs a file;
# each table is then copied with SELECT * into a staging table and checked against the SQLite count.
# The table definitions are generated from the release by gen-schema.sh; a release whose tables
# differ from the committed definitions stops the load.

source "$REPO_ROOT/lib/bio/tools.sh"

CB_BASE="${CB_BASE:-https://ftp.ebi.ac.uk/pub/databases/chembl/ChEMBLdb/latest}"

cb_run() {
    local name release tarball db t s n src tables
    name="$(curl -fsS -A "$BIO_UA" "$CB_BASE/" | grep -oE 'chembl_[0-9]+_sqlite\.tar\.gz' | head -1)"
    release="$(grep -oE '[0-9]+' <<<"$name" | head -1)"
    [ -n "$release" ] || die "no chembl_NN_sqlite.tar.gz in the listing"
    if [ "${CB_FORCE:-0}" != 1 ] && [ "$(ch_query "SELECT count() FROM \`$DB\`.chembl_releases FINAL WHERE release = $release")" -gt 0 ] \
       && [ "$(ch_query "SELECT count() FROM \`$DB\`.chembl_releases FINAL WHERE release = $release")" = "$(ls "$DATASET_DIR"/chembl_*.sql | grep -vc chembl_releases.sql)" ]; then
        log "ChEMBL $release is already loaded"; return 0
    fi
    tarball="$WORK_DIR/$name"
    if [ ! -f "$tarball" ] || [ -e "$tarball.aria2" ]; then
        aria2c -q -c -x 3 -s 3 -U "$BIO_UA" -d "$WORK_DIR" -o "$name" "$CB_BASE/$name" || die "could not download $name"
    fi
    db="$(tar -tzf "$tarball" | grep -E '\.db$' | head -1)"
    [ -f "$WORK_DIR/$db" ] || tar -xzf "$tarball" -C "$WORK_DIR" || die "could not unpack $name"
    db="$WORK_DIR/$db"
    tables="$(ch_local --query "SELECT name FROM sqlite('$db', 'sqlite_master') WHERE type = 'table' AND name NOT LIKE 'sqlite_%' ORDER BY name")"
    for t in $tables; do
        [ -f "$DATASET_DIR/chembl_$t.sql" ] || die "ChEMBL $release has a table without a definition, $t; run chembl/gen-schema.sh"
    done
    for t in $tables; do
        src="$(ch_local --query "SELECT count() FROM sqlite('$db', '$t')")"
        # A rerun after a failure resumes: a table this release already filled is not copied again.
        if [ "${CB_FORCE:-0}" != 1 ] \
           && [ "$(ch_query "SELECT count() FROM \`$DB\`.chembl_releases FINAL WHERE release = $release AND table_name = '$t' AND source_rows = $src")" -gt 0 ] \
           && [ "$(table_rows "chembl_$t")" = "$src" ]; then
            continue
        fi
        s="$(create_staging "chembl_$t")"
        if [ "$src" -gt 0 ]; then
            local CH_INSERT_ARGS=(--min_insert_block_size_bytes 268435456 --max_insert_threads 1)
            ch_insert_local "$s" "SELECT * FROM sqlite('$db', '$t')" || die "chembl_$t failed"
        fi
        n="$(table_rows "$s")"
        [ "$n" = "$src" ] || die "chembl_$t: staged $n of $src rows"
        replace_from_staging "chembl_$t" "$s"
        ch_query "INSERT INTO \`$DB\`.chembl_releases VALUES ($release, '$t', $src, now())"
        log "chembl_$t: $n rows"
    done
    rm -rf "$WORK_DIR"/chembl_*
    log "done: ChEMBL $release, $(wc -w <<<"$tables") tables"
}
