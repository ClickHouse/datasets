# govinfo: every bill and resolution introduced in the United States Congress since 2003.
#
# https://www.govinfo.gov/bulkdata/BILLSTATUS - the Government Publishing Office's own bulk
# data. Works of the US government; public domain, and govinfo says so in every file.
#
# BILLSTATUS is one XML document a bill, zipped by (congress, bill type): twelve congresses
# times eight types is 96 zips and about 600 MB, which is small for what it contains. The
# full text of the bills is a different collection (BILLS) and is not loaded here; this is
# the record of what was introduced, who signed it, what happened to it and what the
# Congressional Research Service said it did.
#
# A congress stays open for two years and govinfo revises a bill whenever anything happens to
# it, so the current congress is re-fetched on every run and the closed ones are taken from
# the ledger.

GOVINFO_BASE="${GOVINFO_BASE:-https://www.govinfo.gov/bulkdata}"
GOVINFO_UA="${GOVINFO_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"

GOVINFO_TYPES="hr s hres sres hjres sjres hconres sconres"

# govinfo_congresses -> every congress BILLSTATUS publishes, oldest first.
govinfo_congresses() {
    curl -fsS --max-time 120 -A "$GOVINFO_UA" -H 'Accept: application/json' \
         "$GOVINFO_BASE/json/BILLSTATUS" \
      | python3 -c "import json,sys;print('\n'.join(sorted(x['name'] for x in json.load(sys.stdin).get('files',[]) if x['name'].isdigit())))"
}

# The congress sitting now. Its records change daily, so it is never taken from the ledger.
govinfo_current() {
    govinfo_congresses | tail -1
}

# tsv-name  table
govinfo_tables() {
    cat <<'LIST'
bills       govinfo_bills
actions     govinfo_bill_actions
sponsors    govinfo_bill_sponsors
subjects    govinfo_bill_subjects
summaries   govinfo_bill_summaries
LIST
}

# govinfo_one <congress> <type> - fetch one zip, parse it, append it, record it.
govinfo_one() {
    local congress="$1" btype="$2"
    local url zip dir out name table n bills current
    current="$(cat "$WORK_DIR/current" 2>/dev/null || echo 0)"
    if [ "$congress" != "$current" ]; then
        n="$(ch_query "SELECT count() FROM \`$DB\`.govinfo_files FINAL WHERE congress = $congress AND bill_type = '$btype'")"
        [ "${n:-0}" -eq 0 ] || return 0
    fi

    url="$GOVINFO_BASE/BILLSTATUS/$congress/$btype/BILLSTATUS-$congress-$btype.zip"
    zip="$WORK_DIR/$congress-$btype.zip"; dir="$WORK_DIR/$congress-$btype"; out="$WORK_DIR/$congress-$btype-tsv"
    curl -fsS --max-time 900 --retry 5 --retry-delay 10 --retry-all-errors \
         -A "$GOVINFO_UA" -o "$zip" "$url" 2>/dev/null \
      || { log "$congress $btype: not published"; rm -f "$zip"; return 0; }
    rm -rf "$dir" "$out"; mkdir -p "$dir" "$out"
    unzip -q -o "$zip" -d "$dir" 2>/dev/null || { rm -rf "$zip" "$dir" "$out"; warn "$congress $btype: bad zip"; return 1; }
    rm -f "$zip"
    python3 "$DATASET_DIR/convert.py" "$dir" "$out" 2>"$out/stats" || { rm -rf "$dir" "$out"; warn "$congress $btype: parse failed"; return 1; }
    rm -rf "$dir"

    while read -r name table; do
        [ -n "$table" ] || continue
        [ -s "$out/$name.tsv" ] || continue
        ch --max_insert_block_size=65536 --query "INSERT INTO \`$DB\`.\`$table\` FORMAT TSV" < "$out/$name.tsv" \
            || { rm -rf "$out"; die "$congress $btype: $table insert failed"; }
    done < <(govinfo_tables)
    bills="$(sed -nE 's/.*bills=([0-9]+).*/\1/p' "$out/stats")"
    rm -rf "$out"
    ch_query "INSERT INTO \`$DB\`.govinfo_files (congress, bill_type, bills) VALUES ($congress, '$btype', ${bills:-0})"
    log "$congress $btype: $(printf "%'d" "${bills:-0}") bills"
}

# govinfo_load - every congress, every bill type.
#
# The current congress is rebuilt rather than appended to: its bills change daily, and with
# no partitions the only way to replace them is to rebuild the tables from every congress.
# That is what GOVINFO_REBUILD does, and the update script uses it.
govinfo_load() {
    local congress btype
    mkdir -p "$WORK_DIR"; govinfo_current > "$WORK_DIR/current"
    while read -r congress; do
        [ -n "$congress" ] || continue
        for btype in $GOVINFO_TYPES; do
            govinfo_one "$congress" "$btype" || true
        done
    done < <(govinfo_congresses)
}

# govinfo_rebuild - drop everything and load it all again. 600 MB, a few minutes.
govinfo_rebuild() {
    local name table
    while read -r name table; do
        [ -n "$table" ] || continue
        ch_query "TRUNCATE TABLE \`$DB\`.\`$table\`"
    done < <(govinfo_tables)
    ch_query "TRUNCATE TABLE \`$DB\`.govinfo_files"
    govinfo_load
}
