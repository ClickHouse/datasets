#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# MagnetDB 2024: a 108 GiB SQLite database distributed only by BitTorrent (Academic Torrents; the
# .torrent is on OSF, project 9eh47). The torrent is fetched with aria2c, which checks every piece
# against the torrent's SHA-1 hashes, unpacked, and each table is read by clickhouse-local in one
# sequential pass and loaded through a staging table that must hold the documented row count.
# Idempotent: a table whose row count matches is skipped.
#   MAGNETDB_LIMIT=<n>  read only the first n rows of each table (smoke tests; the count check
#                       is then skipped and the table is not swapped in)
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse curl aria2 zstd
create_tables

MAGNETDB_TORRENT_URL="${MAGNETDB_TORRENT_URL:-https://osf.io/download/xrp5g/}"
MAGNETDB_INFOHASH=1ce8202af7a500469177ed99de5cd9bf66078de0
MAGNETDB_TORRENTS=28606694
MAGNETDB_FILES=950660089
DBFILE="$WORK_DIR/magnetdb_public.sqlite3"

magnetdb_fetch() {
    if [ -f "$WORK_DIR/unpacked.ok" ] && [ -f "$DBFILE" ]; then
        log "the SQLite database is here"
        return 0
    fi
    if [ ! -s "$WORK_DIR/MagnetDB_2024.torrent" ]; then
        curl -fsSL --retry 5 -o "$WORK_DIR/MagnetDB_2024.torrent" "$MAGNETDB_TORRENT_URL" || die "could not fetch the .torrent from OSF"
    fi
    aria2c -S "$WORK_DIR/MagnetDB_2024.torrent" | grep -qi "Info Hash: $MAGNETDB_INFOHASH" \
        || die "the .torrent on OSF is not the 2024 release ($MAGNETDB_INFOHASH); a new version?"
    log "downloading magnetdb_public.sqlite3.tar.zst (26 GiB) over BitTorrent"
    # --select-file=1: the database only; --seed-time=0: stop as soon as it is complete.
    # --check-integrity re-verifies a partial download against the piece hashes on a re-run.
    aria2c --seed-time=0 --select-file=1 --check-integrity=true --file-allocation=none \
        --bt-stop-timeout=3600 --summary-interval=600 --console-log-level=warn \
        -d "$WORK_DIR" "$WORK_DIR/MagnetDB_2024.torrent" || die "the BitTorrent download failed"
    log "unpacking (108 GiB)"
    rm -f "$DBFILE"
    tar -xf "$WORK_DIR/MagnetDB_2024/magnetdb_public.sqlite3.tar.zst" -I 'zstd -T0' -C "$WORK_DIR" \
        || die "unpacking failed"
    [ -f "$DBFILE" ] || die "the archive did not contain magnetdb_public.sqlite3"
    touch "$WORK_DIR/unpacked.ok"
}

# 0/1 (or NULL for 0) -> Bool, throwing on anything else. if() short-circuits, so throwIf runs
# only on the bad row.
bool01() { echo "if(ifNull($1, 0) IN (0, 1), ifNull($1, 0) = 1, throwIf(1, 'unexpected $1') = 1)"; }

magnetdb_select() {
    case "$1" in
    torrents) cat <<EOF
accurateCast(id, 'UInt32') AS id, name, accurateCast(total_size, 'UInt64') AS total_size,
toDateTime(accurateCast(discovered_on, 'UInt32'), 'UTC') AS discovered_on
FROM sqlite('$DBFILE', 'torrents')
-- The columns left out are empty in this release; stop if one is not.
WHERE throwIf(updated_on IS NOT NULL OR n_seeders IS NOT NULL OR n_leechers IS NOT NULL
              OR modified_on != discovered_on, 'a torrent has seeders, an update or a modified_on') = 0
EOF
    ;;
    files) cat <<EOF
accurateCast(id, 'UInt32') AS id, accurateCast(torrent_id, 'UInt32') AS torrent_id,
accurateCast(size, 'UInt64') AS size, path,
$(bool01 is_readme) AS is_readme, content,
$(bool01 isVideo) AS isVideo, $(bool01 encodingError) AS encodingError,
audio, codec, container, episode, episodeName, excess, extended, garbage, \`group\`, hardcoded,
language, proper, quality, region, repack, resolution, season, title, website, widescreen, year,
movieMatchTitle, movieMatchTitleId, matchScore, filetype, encoder, site, network, month, day,
subtitles, \`3d\` AS three_d, remux, bitDepth, untouched, directorsCut, fps, readnfo, internal,
unrated, hdr, limited, remastered, sbs, documentary, upscaled, genre, internationalCut
FROM sqlite('$DBFILE', 'files')
EOF
    ;;
    *) die "no SELECT for $1" ;;
    esac
}

# <source table> <expected rows>
magnetdb_load() {
    local src="$1" n="$2" table="magnetdb_$1" staged
    if [ -z "${MAGNETDB_LIMIT:-}" ] && [ "${MAGNETDB_FORCE:-0}" != 1 ] && [ "$(table_rows "$table")" = "$n" ]; then
        log "$table already holds all $n rows"
        return 0
    fi
    log "loading $table from the SQLite table $src${MAGNETDB_LIMIT:+ (first $MAGNETDB_LIMIT rows)}"
    staged="$(create_staging "$table")"
    local CH_INSERT_ARGS=(--min_insert_block_size_rows 0 --min_insert_block_size_bytes 536870912)
    if ! ch_insert_local "$staged" "SELECT $(magnetdb_select "$src") ${MAGNETDB_LIMIT:+LIMIT $MAGNETDB_LIMIT}"; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\` $DROP_LIMITS"
        die "the insert into $table failed"
    fi
    if [ -n "${MAGNETDB_LIMIT:-}" ]; then
        log "smoke test: $staged holds $(table_rows "$staged") rows; left in place, not swapped in"
        return 0
    fi
    [ "$(table_rows "$staged")" = "$n" ] || {
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\` $DROP_LIMITS"
        die "the staging table of $table does not hold the documented $n rows"; }
    replace_from_staging "$table" "$staged" move
    log "$table: $(table_rows "$table") rows"
}

magnetdb_fetch
magnetdb_load torrents "$MAGNETDB_TORRENTS"
magnetdb_load files "$MAGNETDB_FILES"
