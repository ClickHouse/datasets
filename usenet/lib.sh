# The UTZOO Usenet archive, 1982-1991.
# https://archive.org/details/utzoo-squashed-fs
#
# 2,084,974 articles off the 141 magnetic tapes Henry Spencer kept at the University of
# Toronto's Department of Zoology - the only surviving record of Usenet's first decade.
# Distributed as a 1.65 GB squashfs image, 11 GB unpacked.
#
# A SQUASHFS, NOT AN ARCHIVE FORMAT ANYTHING STREAMS. There is no way to walk it a file at a
# time the way tarfile walks the Enron tarball, so it is unpacked to disk and walked there -
# 2.1 million files and 11 GB, which is why populate needs the room and cleans up after itself.
#
# THE UPLOAD'S DESCRIPTION IS A JOKE. The item is titled "NOT the UtZoo usenet archive" and the
# description reads "This is absolutely *NOT* the utzoo usenet archive with articles from 1981
# to 1991. I certainly didn't unpack them all and create a squishfs filesystem". It is, and they
# did; the disclaimer is about the copyright position described in usenet_articles.sql.
#
# NO UPDATE SCRIPT. The tapes stopped in 1991 and were read once. See update/README.md.

USENET_URL="${USENET_URL:-https://archive.org/download/utzoo-squashed-fs/utzoo.sqsh}"

# usenet_load <squashfs image>
usenet_load() {
    local img="$1" dir="$WORK_DIR/unpacked" tsv="$WORK_DIR/articles.tsv" stats="$WORK_DIR/tapes.tsv"
    local log_stats="$WORK_DIR/convert.log" tapes articles loaded undated nomid s rows

    rm -rf "$dir"; mkdir -p "$dir"
    log "unpacking $(numfmt --to=iec "$(stat -c%s "$img")") of squashfs"
    unsquashfs -q -d "$dir" "$img" >/dev/null 2>&1 || die "could not unpack the image"

    log "parsing the articles"
    python3 "$DATASET_DIR/convert.py" "$dir" "$tsv" "$stats" 2> "$log_stats" \
        || { rm -rf "$dir" "$tsv"; die "the conversion failed: $(tail -2 "$log_stats")"; }
    rm -rf "$dir"
    read -r tapes articles loaded undated nomid <<<"$(sed -nE 's/.*tapes=([0-9]+) articles=([0-9]+) loaded=([0-9]+) undated=([0-9]+) no_message_id=([0-9]+).*/\1 \2 \3 \4 \5/p' "$log_stats" | tail -1)"
    [ "${articles:-0}" -gt 1500000 ] || { rm -f "$tsv"; die "only ${articles:-0} articles found; this is not the archive this expects"; }
    log "$(printf "%'d" "$tapes") tapes, $(printf "%'d" "$articles") articles, $(printf "%'d" "$undated") undated"

    s="$(create_staging usenet_articles)"
    if ! ch_insert_file "$s" "$tsv" TSV --input_format_null_as_default 0; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; rm -f "$tsv" "$stats"; die "the insert failed"
    fi
    rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$s\`")"
    rm -f "$tsv"
    if [ "${rows:-0}" != "${loaded:-0}" ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; rm -f "$stats"
        die "the converter wrote $loaded articles but $rows rows were inserted"
    fi
    replace_from_staging usenet_articles "$s"

    # The per-tape ledger comes straight from the converter's own tally. The stats file has the
    # five counted columns and the table has six, so it is read through a SELECT that supplies
    # loaded_at rather than streamed in as TSV, which would misalign on the missing column.
    s="$(create_staging usenet_tapes)"
    ch_insert_local "$s" "
        SELECT tape, articles, rows_loaded, undated, no_message_id, now() AS loaded_at
        FROM file('$stats', TSV,
                  'tape String, articles UInt64, rows_loaded UInt64, undated UInt64, no_message_id UInt64')" \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; rm -f "$stats"; die "the tape ledger insert failed"; }
    replace_from_staging usenet_tapes "$s"
    rm -f "$stats"
    log "usenet_articles: $(printf "%'d" "$rows") articles from $(table_rows usenet_tapes) tapes"
}
