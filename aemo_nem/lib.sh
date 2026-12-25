# AEMO's National Electricity Market data: https://nemweb.com.au/Data_Archive/Wholesale_Electricity/MMSDM/
#
# One archive a month since July 2009, about 1.6 TB zipped. Until 2014 a month is one zip of zips; since
# 2015 it is a directory. tools/inventory.py lists both kinds alike, tables.tsv says which table a file
# belongs to, and load.py reads the files.
#
# LICENSE. AEMO gives "general permission for anyone to use AEMO Material for any purpose, but only with
# accurate and appropriate attribution": https://www.aemo.com.au/privacy-and-legal-notices/copyright-permissions
#
# IDEMPOTENT BY CONSTRUCTION. Every table is a ReplacingMergeTree on AEMO's own primary key, versioned by the
# month of the archive. Many files repeat rows: the registration tables are complete snapshots every month,
# and INTERMITTENT_GEN_SCADA reaches back a year. An insert that died before its ledger row is simply
# done again.
#
# BE GENTLE. The site answers "403 Website is unavailable" for some minutes after too many requests: with 16
# connections open, and again with three that fetched tiny files. A batch holds one connection, AEMO_JOBS
# is 2, and all of them together start one request a second. load.py waits when it is refused, and exits
# 75 if that does not help, which stops the run.

AEMO_JOBS="${AEMO_JOBS:-2}"
export AEMO_PACE="${AEMO_PACE:-1}" AEMO_PACE_FILE="$STATE_DIR/pace"
AEMO_BATCH_BYTES="${AEMO_BATCH_BYTES:-1000000000}"
AEMO_BATCH_FILES="${AEMO_BATCH_FILES:-60}"
AEMO_INVENTORY_DAYS="${AEMO_INVENTORY_DAYS:-20}"

# aemo_inventory - $WORK_DIR/files.tsv, listed again when it is older than AEMO_INVENTORY_DAYS
aemo_inventory() {
    local f="$STATE_DIR/files.tsv"
    if [ ! -s "$f" ] || [ -n "$(find "$f" -mtime +"$AEMO_INVENTORY_DAYS")" ]; then
        log "listing the archive"
        python3 -I "$DATASET_DIR/tools/inventory.py" > "$f.tmp" 2> "$f.log" || die "could not list the archive; see $f.log"
        [ "$(cut -f1 "$f.tmp" | sort -u | wc -l)" -ge 209 ] || die "the listing has fewer months than the archive had in 2026"
        mv "$f.tmp" "$f"
    fi
    echo "$f"
}

# aemo_plan - writes one batch file per insert into $WORK_DIR/plan, core tables first
aemo_plan() {
    local files; files="$(aemo_inventory)" || return 1
    rm -rf "$WORK_DIR/plan"; mkdir -p "$WORK_DIR/plan"
    ch_query "SELECT table, formatDateTime(archive_month, '%Y_%m'), folder, file, bytes FROM \`$DB\`.aemo_files FINAL FORMAT TSV" \
        > "$WORK_DIR/loaded.tsv" || return 1
    python3 "$DATASET_DIR/tools/plan.py" "$DATASET_DIR/tables.tsv" "$files" "$WORK_DIR/loaded.tsv" "$WORK_DIR/plan" \
        "$AEMO_BATCH_BYTES" "$AEMO_BATCH_FILES"
}

# aemo_load_batch <batch file> - its name is <number>.<table>
aemo_load_batch() {
    local b="$1" t work qid want got st
    t="${b##*.}"
    work="$WORK_DIR/batch-$(basename "$b")"
    rm -rf "$work"; mkdir -p "$work"
    ch_query "SELECT name, type, is_in_sorting_key FROM system.columns WHERE database = '$DB' AND table = '$t' ORDER BY position FORMAT TSVRaw" \
        > "$work/structure.tsv" || return 1
    [ -s "$work/structure.tsv" ] || { warn "$t does not exist"; return 1; }
    qid="aemo-$t-$(basename "$b" | cut -d. -f1)-$(date -u +%s)-$$"
    # Blocks under 1 GiB, so that every part is one object on the disk. `|| true` would reset PIPESTATUS,
    # so the statuses are taken in the same list: the reader's is the one that says why.
    { python3 -I "$DATASET_DIR/load.py" "$b" "$work/structure.tsv" "$work" "$work/ledger.tsv" \
        | ch --query_id "$qid" --max_insert_threads 1 --min_insert_block_size_rows 20000000 \
             --min_insert_block_size_bytes 805306368 --query "INSERT INTO \`$DB\`.\`$t\` FORMAT Native" \
             2> "$work/client.err"; st=("${PIPESTATUS[@]}"); } || true
    [ "${st[0]}" = 0 ] || { rm -rf "$work"; return "${st[0]}"; }
    want="$(awk -F'\t' '{ n += $4 } END { printf "%d", n }' "$work/ledger.tsv")"
    # Files without a single row are common (a month with no market suspension), and the client calls
    # an empty insert an error.
    if [ "$want" != 0 ] && [ "${st[1]}" != 0 ]; then
        warn "$t: the insert failed: $(head -c 600 "$work/client.err")"
        rm -rf "$work"; return 1
    fi
    got=0; [ "$want" = 0 ] || got="$(inserted_rows "$qid")"
    if [ "$got" != "$want" ]; then
        warn "$t: the files hold $want rows and the insert wrote $got; not recording them"
        rm -rf "$work"; return 1
    fi
    awk -F'\t' -v OFS='\t' -v t="$t" '{ gsub("_", "-", $1); print t, $1 "-01", $2, $3, $5, $4 }' "$work/ledger.tsv" \
        | ch --query "INSERT INTO \`$DB\`.aemo_files (table, archive_month, folder, file, bytes, rows) FORMAT TSV" || return 1
    rm -rf "$work"
}
