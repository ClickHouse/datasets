#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 30d
# Loads the SegCLR embeddings of H01 and MICrONS: 70,000 ZIP shards, 28.6 TB, a few consecutive shards per insert, with a ledger. Resumable.
#
# A shard is a ZIP of <segment id>.csv files without a header: node_id, x, y, z, then the embedding. A
# segment is in exactly one shard (md5 of its id), so units never share a segment.
#
# A UNIT IS ONE BLOCK AND ONE PART. It is converted to a local file first and checked there against the
# archives' own directories; the insert is a single block with a deduplication token, so it lands whole or
# not at all, and a repeated one adds nothing. The ledger row follows the insert. Units are sized to
# stay below the 1 GiB packed-part threshold, so a new part is a single object.
#
# SEGCLR_PARALLEL (3): units at a time; each takes about four cores while it parses and 2 GB on the writer.
# SEGCLR_LAST_UNIT: only that many units of each table, for smoke tests.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse curl jq python3
create_tables
rm -rf "$WORK_DIR"/unit-*
G=https://storage.googleapis.com
FAILED="$WORK_DIR/failed"; : > "$FAILED"

# plan <table> <bucket> <prefix> <shards>: "<shard> <bytes>" of every shard; the set must be complete
plan() {
    local f="$STATE_DIR/$1.plan" d
    [ ! -s "$f" ] || return 0
    for d in 0 1 2 3 4 5 6 7 8 9; do ( set -e; tok=""
        while :; do
            p="$(curl -sSf --retry 5 -m 120 -G "$G/storage/v1/b/$2/o" --data-urlencode "prefix=$3$d" --data-urlencode "fields=nextPageToken,items(name,size)" ${tok:+--data-urlencode "pageToken=$tok"})"
            jq -r '.items[]? | "\(.name | split("/")[-1] | rtrimstr(".zip")) \(.size)"' <<<"$p"
            tok="$(jq -r '.nextPageToken // empty' <<<"$p")"; [ -n "$tok" ] || break
        done > "$WORK_DIR/$1.$d" ) & done
    wait
    cat "$WORK_DIR/$1".[0-9] | sort -n > "$f.tmp"
    cut -d' ' -f1 "$f.tmp" | cmp -s - <(seq 0 "$(($4 - 1))") || die "$1: the listing is not exactly shards 0..$(($4 - 1))"
    mv "$f.tmp" "$f"
    log "$1: $4 shards, $(awk '{s += $2} END {printf "%.2f", s / 1e12}' "$f") TB"
}

# unit <table> <url prefix> <dimensions> <first shard> <shards>
unit() {
    local t="$1" url="$2" dim="$3" a="$4" n="$5" w="$WORK_DIR/unit-$1-$4" i want bytes=0 list segs got rows
    rm -rf "$w"; mkdir -p "$w"
    curl -sSf --retry 8 --retry-all-errors -m 3600 -Z --parallel-max 5 -o "$w/#1.zip" "$url[$a-$((a + n - 1))].zip" || { warn "$t/$a: the download failed"; return 1; }
    for ((i = a; i < a + n; i++)); do
        want="$(awk -v s="$i" '$1 == s {print $2; exit}' "$STATE_DIR/$t.plan")"
        [ "$(stat -c %s "$w/$i.zip" 2>/dev/null)" = "$want" ] || { warn "$t/$i: not $want bytes"; return 1; }
        bytes=$((bytes + want))
    done
    segs="$(python3 -I -c 'import sys, zipfile; print(sum(i.file_size > 0 for f in sys.argv[1:] for i in zipfile.ZipFile(f).infolist()))' "$w"/*.zip)" || return 1
    list="$(seq -s, "$a" $((a + n - 1)))"; [ "$n" = 1 ] || list="{$list}"
    ch_local --max_threads 5 --query "
        SELECT accurateCast(replaceOne(_file, '.csv', ''), 'UInt64') AS segment_id, node_id,
            accurateCast(x, 'UInt32') AS x, accurateCast(y, 'UInt32') AS y, accurateCast(z, 'UInt32') AS z, [$(seq -s, -f 'e%g' 0 $((dim - 1)))] AS embedding
        FROM file('$w/$list.zip :: *.csv', CSV, 'node_id UInt32, x Float64, y Float64, z Float64, $(seq -s, -f 'e%g Float32' 0 $((dim - 1)))')
        INTO OUTFILE '$w/rows.native' FORMAT Native" || { warn "$t/$a: could not parse"; return 1; }
    rm -f "$w"/*.zip
    read -r rows got <<<"$(ch_local --query "SELECT count(), uniqExact(segment_id) FROM file('$w/rows.native', Native) FORMAT TSV")"
    [ "${rows:-0}" -gt 0 ] && [ "$got" = "$segs" ] || { warn "$t/$a: parsed ${got:-nothing} segments, the archives have $segs"; return 1; }
    ch --max_insert_threads 1 --max_memory_usage 12000000000 --min_insert_block_size_rows 0 --min_insert_block_size_bytes 8000000000 \
        --insert_deduplicate 1 --insert_deduplication_token "$t:$a:$n" --query "INSERT INTO \`$DB\`.\`$t\` FORMAT Native" < "$w/rows.native" \
        || { warn "$t/$a: the insert failed"; return 1; }
    ch_query "INSERT INTO \`$DB\`.segclr_files (table, first_shard, shards, bytes, segments, rows, loaded_at) VALUES ('$t', $a, $n, $bytes, $segs, $rows, now())" || return 1
    rm -rf "$w"
}

# load <table> <bucket> <prefix> <dimensions> <shards> <shards per unit>
load() {
    local t="$1" units a
    plan "$1" "$2" "$3" "$5"
    ch_query "ALTER TABLE \`$DB\`.\`$t\` MODIFY SETTING non_replicated_deduplication_window = 100000, min_bytes_for_full_part_storage = 1073741824"
    units=$(( ($5 + $6 - 1) / $6 )); [ "${SEGCLR_LAST_UNIT:-$units}" -ge "$units" ] || units="$SEGCLR_LAST_UNIT"
    ch_query "SELECT first_shard FROM \`$DB\`.segclr_files WHERE table = '$t' FORMAT TSV" | sort > "$WORK_DIR/$t.loaded"
    log "$t: $(wc -l < "$WORK_DIR/$t.loaded") of $units units are loaded"
    for a in $(seq 0 "$6" $(( (units - 1) * $6 )) | LC_ALL=C sort | LC_ALL=C comm -23 - <(LC_ALL=C sort "$WORK_DIR/$t.loaded") | sort -n); do
        while [ "$(jobs -rp | wc -l)" -ge "${SEGCLR_PARALLEL:-3}" ]; do wait -n || true; done
        [ "$(wc -l < "$FAILED")" -lt 20 ] || { wait; die "20 units failed: the source or the writer is refusing; run it again later"; }
        ( unit "$t" "$G/$2/$3" "$4" "$a" "$6" || { sleep 60; unit "$t" "$G/$2/$3" "$4" "$a" "$6"; } || { echo "$t/$a" >> "$FAILED"; warn "$t/$a: gave up"; } ) </dev/null &
    done
    wait
    [ "$(ch_query "SELECT uniqExact(first_shard) FROM \`$DB\`.segclr_files WHERE table = '$t'")" = "$units" ] || { warn "$t: not every unit is loaded; run it again"; return 0; }
    [ "$(table_rows "$t")" = "$(ch_query "SELECT sum(rows) FROM \`$DB\`.segclr_files WHERE table = '$t'")" ] || die "$t disagrees with its ledger"
    log "$t: complete, $(table_rows "$t") rows"
}

M=minnie/minnie65
load segclr_h01           h01-release   data/20230118/c3/embeddings/segclr_nm_coord_csvzips/         64  10000 5
load segclr_minnie65_v343 iarpa_microns $M/embeddings_m343/segclr_nm_coord_public_offset_csvzips/    64  10000 5
load segclr_minnie65_v943 iarpa_microns $M/embeddings_m943/segclr_nm_coord_public_offset_csvzips/    128 50000 4
[ ! -s "$FAILED" ] || die "$(wc -l < "$FAILED") units failed; run it again"
log "all tables are loaded"
