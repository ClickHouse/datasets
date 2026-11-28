# MangaBaka: a catalogue of manga, manhwa, manhua and light novels, from its nightly dump.
#
# https://mangabaka.org/developers/dumps - CC BY-NC-SA 4.0 for MangaBaka's own data; the
# per-site entries in `sources` stay under each upstream site's terms. See LICENSE-mangabaka.txt.
#
# series.full.jsonl.zst is regenerated every night: 590 MB compressed, 5.8 GB of JSON lines, one
# line per series. The "full" variant rather than the plain one because it has the cover URLs
# and complete tag objects; what it adds beyond that - each upstream site's raw API response,
# 1.6 GB of it - convert.py drops. See the README.
#
# A snapshot of a catalogue that is edited continuously, so both tables are replaced whole.

MANGABAKA_URL="${MANGABAKA_URL:-https://api.mangabaka.org/v1/database/series.full.jsonl.zst}"

# mangabaka_load <table> <jsonl> <rows>
mangabaka_load() {
    local t="$1" f="$2" want="$3" staged n
    staged="$(create_staging "$t")"
    if ! ch --input_format_skip_unknown_fields=0 \
            --query "INSERT INTO \`$DB\`.\`$staged\` FORMAT JSONEachRow" < "$f"; then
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
}

mangabaka_run() {
    local zst="$WORK_DIR/series.full.jsonl.zst" out="$WORK_DIR/out" series tags
    fetch "$MANGABAKA_URL" "$zst" || die "could not download the dump"
    rm -rf "$out"
    # zstd checks its frame checksum, so a truncated or corrupted download fails here rather than
    # loading part of the catalogue.
    zstd -dcq "$zst" | python3 "$DATASET_DIR/convert.py" "$out" > "$WORK_DIR/counts.tsv" \
        || die "the conversion failed"
    IFS=$'\t' read -r series tags < "$WORK_DIR/counts.tsv"
    [ "${series:-0}" -gt 0 ] && [ "${tags:-0}" -gt 0 ] || die "the conversion produced nothing"
    # The vocabulary first: a run that dies between the two leaves new tags with old series,
    # which is harmless, rather than series pointing at tags that are not loaded.
    mangabaka_load mangabaka_tags "$out/tags.jsonl" "$tags"
    mangabaka_load mangabaka_series "$out/series.jsonl" "$series"
    rm -rf "$out"
    log "done: $(printf "%'d" "$series") series, $(printf "%'d" "$tags") tags"
}
