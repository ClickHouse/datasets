#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 1h
# The BitTorrent Peer Collector data set (UZH Communication Systems Group, 9-10 May 2016): one zip of
# five tab-separated files, one per source the collector asked. Each line is one reply:
#   trackers: <unix ms> <request> <seeders> <leechers> <total> <peer token>...
#   DHT:      <unix ms> <request> <peer token>...
# Loaded through a staging table that must hold every line of the five files.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse curl
create_tables

BTPC_URL="${BTPC_URL:-http://files.ifi.uzh.ch/CSG/research/viola/btpc20160509.zip}"
BTPC_BYTES=670649213
BTPC_ROWS=450067
TABLE=bittorrent_peer_collector_replies

if [ "$(table_rows "$TABLE")" = "$BTPC_ROWS" ] && [ "${BTPC_FORCE:-0}" != 1 ]; then
    log "$TABLE already holds all $BTPC_ROWS replies"
    exit 0
fi

zip="$WORK_DIR/btpc20160509.zip"
if [ "$(stat -c %s "$zip" 2>/dev/null || echo 0)" != "$BTPC_BYTES" ]; then
    log "downloading btpc20160509.zip"
    curl -fsSL --retry 5 -o "$zip.part" "$BTPC_URL" || die "the download failed"
    mv "$zip.part" "$zip"
fi
[ "$(stat -c %s "$zip")" = "$BTPC_BYTES" ] || die "btpc20160509.zip is $(stat -c %s "$zip") bytes, expected $BTPC_BYTES"
rm -rf "$WORK_DIR/x"; mkdir -p "$WORK_DIR/x"
unzip -q "$zip" -d "$WORK_DIR/x" || die "unzip failed"
[ "$(ls "$WORK_DIR"/x/*.tdv | wc -l)" = 5 ] || die "expected five .tdv files in the zip: $(ls "$WORK_DIR/x")"

# Every field must be an integer: toUInt32 / toInt64 throw on anything else, including the empty
# string a short tracker line would leave in a count. A tracker reply's total must be
# seeders + leechers.
staged="$(create_staging "$TABLE")"
if ! ch_insert_local "$staged" "
    WITH splitByChar('\t', line) AS f, _file = 'router.bittorrent.com.tdv' AS dht, if(dht, 3, 6) AS first_peer
    SELECT
        replaceRegexpOne(_file, '\\.tdv\$', '') AS source,
        dht AS is_dht,
        fromUnixTimestamp64Milli(toInt64(f[1]), 'UTC') AS time,
        toUInt32(f[2]) AS request,
        if(dht, NULL, toUInt32(f[3])) AS seeders,
        if(dht, NULL, toUInt32(f[4])) AS leechers,
        if(dht, NULL, toUInt32(f[5])) AS total,
        arrayMap(x -> toInt64(x), arraySlice(f, first_peer)) AS peers
    FROM file('$WORK_DIR/x/*.tdv', LineAsString)"; then
    ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\` $DROP_LIMITS"
    die "the insert failed"
fi
n="$(table_rows "$staged")"
bad="$(ch_query "SELECT countIf(NOT is_dht AND total != seeders + leechers) FROM \`$DB\`.\`$staged\`")"
if [ "$n" != "$BTPC_ROWS" ] || [ "$bad" != 0 ]; then
    ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\` $DROP_LIMITS"
    die "staging holds $n replies (expected $BTPC_ROWS), $bad with total != seeders + leechers"
fi
replace_from_staging "$TABLE" "$staged" move
rm -rf "$WORK_DIR/x"
log "$TABLE: $(table_rows "$TABLE") replies"
