#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 3h
# Andy Pavlo's BitTorrent User Activity Traces (CMU / Brown, 28 Oct - 9 Dec 2008): eight gzipped CSV
# dumps of the crawler's MySQL tables, 2.6 GB. Each file is checked against the byte size it was
# published with, then loaded through a staging table that must hold exactly the expected rows.
# Idempotent: a table whose row count already matches is skipped.
#   BUA_FORCE=1  reload every table even if its count matches
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse aria2
create_tables

BUA_BASE="${BUA_BASE:-https://db.cs.cmu.edu/files/data/torrent}"

# <file> <bytes as published> <data rows>
BUA_FILES=(
    "tracker.csv.gz 44144 2019"
    "peer.csv.gz 47624334 3570587"
    "torrent.csv.gz 4601996 56075"
    "torrentsnapshot.csv.gz 247365136 14557461"
    "peersnapshots-01.csv.gz 587356479 30979064"
    "peersnapshots-02.csv.gz 621142348 30979065"
    "peersnapshots-03.csv.gz 595364527 30979065"
    "peersnapshots-04.csv.gz 564994248 30979066"
)

bua_download() {
    local spec f bytes urls=()
    for spec in "${BUA_FILES[@]}"; do
        read -r f bytes _ <<<"$spec"
        if [ "$(stat -c %s "$WORK_DIR/$f" 2>/dev/null || echo 0)" = "$bytes" ] && [ ! -f "$WORK_DIR/$f.aria2" ]; then
            continue
        fi
        urls+=("$BUA_BASE/$f")
    done
    if [ ${#urls[@]} -gt 0 ]; then
        log "downloading ${#urls[@]} file(s) from db.cs.cmu.edu"
        aria2c -c -x 4 -j 8 --file-allocation=none --max-tries=10 --retry-wait=30 \
            --console-log-level=warn --summary-interval=0 -d "$WORK_DIR" -Z "${urls[@]}" \
            || die "the download failed"
    fi
    for spec in "${BUA_FILES[@]}"; do
        read -r f bytes _ <<<"$spec"
        [ "$(stat -c %s "$WORK_DIR/$f")" = "$bytes" ] \
            || die "$f is $(stat -c %s "$WORK_DIR/$f") bytes, expected $bytes; the source changed?"
    done
}

# The dumps write NULL as the string None. ts() turns it into NULL and parses anything else strictly:
# parseDateTime throws on a value that is not 'YYYY-MM-DD hh:mm:ss'. The source gives no time zone;
# the wall clock is kept as written, in a UTC column so that it displays unchanged everywhere.
ts()  { echo "parseDateTime($1, '%Y-%m-%d %H:%i:%s', 'UTC')"; }
tsn() { echo "if($1 = 'None', NULL, $(ts "$1"))"; }
# A count that is None (the tracker did not say) is NULL; anything else must be a UInt32.
un()  { echo "if($1 = 'None', NULL, accurateCast($1, 'UInt32'))"; }

# <table> -> "<files glob> | <structure> | <select>"
bua_source() {
    case "$1" in
    trackers) echo "tracker.csv.gz|id UInt32, url String, created String|id, url, $(ts created) AS created" ;;
    peers) echo "peer.csv.gz|id UInt32, ipaddress String, useragent String, country String, last_seen String, created String|id, ipaddress, useragent, country, $(ts last_seen) AS last_seen, $(ts created) AS created" ;;
    torrents) echo "torrent.csv.gz|id UInt32, source String, category String, first_checked String, last_checked String, last_peer String, last_tracker String, status String, info_url String, torrent_url String, info_hash String, name String, created String, updated String, closed String|id, source, category, $(tsn first_checked) AS first_checked, $(tsn last_checked) AS last_checked, $(tsn last_peer) AS last_peer, $(tsn last_tracker) AS last_tracker, status, info_url, torrent_url, info_hash, name, $(ts created) AS created, $(ts updated) AS updated, $(tsn closed) AS closed" ;;
    torrent_snapshots) echo "torrentsnapshot.csv.gz|id UInt32, torrent_id UInt32, tracker_id UInt32, status String, num_peers UInt32, num_complete String, num_incomplete String, num_seeds UInt32, num_uploads UInt32, num_connections UInt32, distributed_copies Float32, created String|* EXCEPT (num_complete, num_incomplete, created), $(un num_complete) AS num_complete, $(un num_incomplete) AS num_incomplete, $(ts created) AS created" ;;
    peer_snapshots) echo "peersnapshots-0{1,2,3,4}.csv.gz|id UInt32, peer_id UInt32, torrent_snapshot_id UInt32, upload_speed Float32, download_speed Float32, payload_upload_speed Float32, payload_download_speed Float32, total_upload UInt64, total_download UInt64, fail_count UInt16, hashfail_count UInt16, progress Float64, created String|* EXCEPT created, $(ts created) AS created" ;;
    *) die "no source for $1" ;;
    esac
}

# <table> <expected rows>
bua_load() {
    local short="$1" n="$2" table="bittorrent_user_activity_$1" spec glob structure select staged
    if [ "${BUA_FORCE:-0}" != 1 ] && [ "$(table_rows "$table")" = "$n" ]; then
        log "$table already holds all $n rows"
        return 0
    fi
    spec="$(bua_source "$short")"
    glob="${spec%%|*}"; spec="${spec#*|}"
    structure="${spec%%|*}"; select="${spec#*|}"
    log "loading $table ($n rows)"
    staged="$(create_staging "$table")"
    # Typed CSV input: a value that does not parse as its column's type is an error, not a default.
    if ! ch_insert_local "$staged" "SELECT $select FROM file('$WORK_DIR/$glob', CSVWithNames, '$structure')" \
            --input_format_allow_errors_num 0 --input_format_csv_empty_as_default 0 \
            --input_format_null_as_default 0; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\` $DROP_LIMITS"
        die "the insert into $table failed"
    fi
    [ "$(table_rows "$staged")" = "$n" ] || {
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\` $DROP_LIMITS"
        die "the staging table of $table does not hold $n rows"; }
    replace_from_staging "$table" "$staged" move
    log "$table: $(table_rows "$table") rows"
}

bua_download
bua_load trackers 2019
bua_load torrents 56075
bua_load peers 3570587
bua_load torrent_snapshots 14557461
bua_load peer_snapshots 123916260
