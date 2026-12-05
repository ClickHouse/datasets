#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 3h
# The UMass BitTorrent tracker logs (Bellissimo, Shenoy and Levine, 2003): three CD images holding
# 2,248 half-hourly wget snapshots of the statistics pages of two trackers. The images are checked
# against their published sizes, the snapshot tarballs are taken out of them with 7z, parse.py
# reads every page straight out of the tarballs into three TSV files, and each table goes through
# a staging table that must hold exactly the rows the parse produced and was measured to produce.
# Idempotent: a table whose row count already matches is skipped.
#   ALLUVION_FORCE=1  reload every table even if its count matches
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse aria2
command -v 7z >/dev/null || apt_install 7zip
create_tables

ALLUVION_BASE="${ALLUVION_BASE:-https://skulddata.cs.umass.edu/traces/network}"
ALLUVION_ISOS=("chunk1.iso 723976192 841" "chunk2.iso 724008960 715" "chunk3.iso 646479872 692")
ALLUVION_SNAPSHOTS=2248
# What parse.py produced from these images when the loader was written (2026-12-05).
ALLUVION_ROWS_listings=1103192
ALLUVION_ROWS_sessions=10540156
ALLUVION_ROWS_pages=24370

alluvion_have_all() {
    local t
    for t in listings sessions pages; do
        local v="ALLUVION_ROWS_$t"
        [ "$(table_rows "bittorrent_alluvion_$t")" = "${!v}" ] || return 1
    done
}
if [ "${ALLUVION_FORCE:-0}" != 1 ] && alluvion_have_all; then
    log "all three tables hold their rows"
    exit 0
fi

mkdir -p "$WORK_DIR/iso"
for spec in "${ALLUVION_ISOS[@]}"; do
    read -r f bytes _ <<<"$spec"
    if [ "$(stat -c %s "$WORK_DIR/iso/$f" 2>/dev/null || echo 0)" != "$bytes" ] || [ -f "$WORK_DIR/iso/$f.aria2" ]; then
        log "downloading $f"
        aria2c -c -x 4 --file-allocation=none --max-tries=10 --retry-wait=30 --console-log-level=warn \
            --summary-interval=0 -d "$WORK_DIR/iso" -o "$f" "$ALLUVION_BASE/$f" || die "downloading $f failed"
    fi
    [ "$(stat -c %s "$WORK_DIR/iso/$f")" = "$bytes" ] || die "$f is $(stat -c %s "$WORK_DIR/iso/$f") bytes, expected $bytes"
done

# The images hold nothing but <YYYYMMDDhhmmss>.tar.gz files; 7z e puts them, flat, in a directory
# of their own. Each image must yield the number of tarballs it lists.
rm -rf "$WORK_DIR/tgz" "$WORK_DIR/parsed"; mkdir -p "$WORK_DIR/tgz"
for spec in "${ALLUVION_ISOS[@]}"; do
    read -r f _ n <<<"$spec"
    [ "$(7z l "$WORK_DIR/iso/$f" | grep -cE ' [0-9]{14}\.tar\.gz$')" = "$n" ] || die "$f does not list $n snapshot tarballs"
    7z e -y -o"$WORK_DIR/tgz" "$WORK_DIR/iso/$f" '*.tar.gz' >/dev/null || die "extracting $f failed"
done
[ "$(ls "$WORK_DIR/tgz" | grep -cE '^[0-9]{14}\.tar\.gz$')" = "$ALLUVION_SNAPSHOTS" ] || die "expected $ALLUVION_SNAPSHOTS tarballs"
[ "$(ls "$WORK_DIR/tgz" | wc -l)" = "$ALLUVION_SNAPSHOTS" ] || die "the images held something besides the tarballs"

log "parsing $ALLUVION_SNAPSHOTS snapshots"
python3 -I "$DATASET_DIR/parse.py" "$WORK_DIR/tgz" "$WORK_DIR/parsed" || die "parse.py failed"
log "pages that could not be parsed: $(wc -l < "$WORK_DIR/parsed/malformed.tsv") (see parsed/malformed.tsv)"

# <table> <structure of the TSV> <select>
alluvion_load() {
    local short="$1" structure="$2" select="$3" table="bittorrent_alluvion_$1" v="ALLUVION_ROWS_$1" staged n
    n="$(wc -l < "$WORK_DIR/parsed/$short.tsv")"
    [ "$n" = "${!v}" ] || die "parse.py produced $n $short rows, ${!v} expected"
    log "loading $table ($n rows)"
    staged="$(create_staging "$table")"
    if ! ch_insert_local "$staged" "SELECT $select FROM file('$WORK_DIR/parsed/$short.tsv', TSV, '$structure')" \
            --input_format_allow_errors_num 0 --input_format_tsv_empty_as_default 0 --input_format_null_as_default 0; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\` $DROP_LIMITS"
        die "the insert into $table failed"
    fi
    [ "$(table_rows "$staged")" = "$n" ] || {
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\` $DROP_LIMITS"
        die "the staging table of $table does not hold $n rows"; }
    replace_from_staging "$table" "$staged" move
    log "$table: $(table_rows "$table") rows"
}

ts() { echo "parseDateTime($1, '%Y-%m-%d %H:%i:%s', 'UTC')"; }
alluvion_load listings \
    "tracker String, snapshot String, server_time String, info_hash String, size UInt64, uploaded String, complete UInt32, incomplete UInt32" \
    "tracker, $(ts snapshot) AS snapshot, $(ts server_time) AS server_time, info_hash, size, $(ts uploaded) AS uploaded, complete, incomplete"
alluvion_load sessions \
    "tracker String, snapshot String, server_time String, info_hash String, torrent_size UInt64, is_complete UInt8, rank UInt32, peer_id String, remaining UInt64, downloaded UInt64, uploaded UInt64, connected Int32, ipid Nullable(String)" \
    "tracker, $(ts snapshot) AS snapshot, $(ts server_time) AS server_time, info_hash, torrent_size, accurateCast(is_complete, 'Bool') AS is_complete, rank, peer_id, remaining, downloaded, uploaded, connected, ipid"
alluvion_load pages \
    "tracker String, snapshot String, kind String, count UInt32" \
    "tracker, $(ts snapshot) AS snapshot, kind, count"
rm -rf "$WORK_DIR/tgz"
log "done; the images stay in $WORK_DIR/iso for a reload"
