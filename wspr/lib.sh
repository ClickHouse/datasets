# WSPRnet's monthly spot archive: https://www.wsprnet.org/archive/
#
# A plain Apache directory listing of `wsprspots-YYYY-MM.csv.gz`, anonymous, no user agent needed,
# 219 files from 2008-03, 195 GB compressed, about twelve billion rows. Each month is also offered
# as `.zip`; the gz is taken because ClickHouse decompresses it by extension and the zip is 5%
# bigger for the same bytes.
#
# Measured 2026-10-16: wsprspots-2015-06.csv.gz is 143,125,600 bytes and 7,668,484 rows, and it
# downloaded in 1.3 s - about 113 MB/s. The whole archive is roughly half an hour of wire time,
# which is why nothing here is mirrored to R2 first: the origin is faster than our own mirror would
# be, and 195 GB of raw copies would cost more to keep than the table does.
#
# The files are read by the *server*, straight from the URL, rather than downloaded and piped
# through clickhouse-local. Three reasons: 195 GB never touches local disk, the insert is one
# server-side query so `written_rows` in query_log is the real count, and a month is a single
# statement that either lands or does not.
#
# THE ARCHIVE HAS STOPPED. The newest file is wsprspots-2026-05.csv.gz and it holds three hours of
# data - 2026-05-01 00:00 to 02:59 - with a modification time of 2026-05-24. Everything after that
# is 404. The data did not stop; the volunteer-run job that cuts the monthly files did, some time
# on 1 May 2026. So this dataset is complete to 2026-05-01 and then ends, and the update script
# below exists to notice the day that changes rather than to do anything in the meantime. There is
# a live mirror of the same spots at db1.wspr.live, which is 500 million rows ahead of the archive
# and which we cannot use: it forbids commercial use of its service.

WSPR_BASE="${WSPR_BASE:-https://www.wsprnet.org/archive}"
# Two months at a time. A recent month is 3+ GB compressed and 200 M rows, so this is bounded by
# how fast ClickHouse can sort and write, not by the network - and the machine runs other backfills.
WSPR_JOBS="${WSPR_JOBS:-2}"
WSPR_FIRST_MONTH="${WSPR_FIRST_MONTH:-2008-03}"
WSPR_CURL=(curl -sS --fail --retry 5 --retry-delay 3 --max-time 300 -L)

# The 15 columns of the archive CSV, which have not changed since 2008 - verified on 2008-03,
# 2012-06, 2015-06, 2019-06, 2023-06, 2026-04 and 2026-05, all 15 fields in the same order. The
# file has no header. Named c1..c15 here and given meaning in wspr_select, so that the one place
# the column *order* is asserted is this string.
WSPR_STRUCTURE='c1 UInt64, c2 UInt32, c3 String, c4 String, c5 Int16, c6 Float64, c7 String, c8 String, c9 Int16, c10 Int16, c11 UInt32, c12 UInt16, c13 Int16, c14 String, c15 Int8'

# wspr_index - "<YYYY-MM><TAB><bytes>" for every monthly file the archive lists. One listing,
# cached for a day; it is a 100 KB page and it changes once a month at most.
wspr_index() {
    local f="$STATE_DIR/index.tsv"
    if [ -s "$f" ] && [ "$(( $(date +%s) - $(stat -c %Y "$f") ))" -lt 86400 ]; then
        cat "$f"; return 0
    fi
    mkdir -p "$STATE_DIR"
    # The sizes in the listing are human-readable ("3.4G"), which is all this needs them for: the
    # ledger records the real Content-Length, taken at load time.
    "${WSPR_CURL[@]}" "$WSPR_BASE/" 2>/dev/null \
    | grep -oE 'wsprspots-[0-9]{4}-[0-9]{2}\.csv\.gz">[^<]*</a></td><td align="right">[^<]*</td><td align="right">[^<]*' \
    | sed -E 's#wsprspots-([0-9]{4}-[0-9]{2})\.csv\.gz".*<td align="right">\s*([0-9.]+[KMG]?)\s*$#\1\t\2#' \
    | sort -u > "$f.tmp"
    [ -s "$f.tmp" ] || { rm -f "$f.tmp"; die "the archive listing produced no files"; }
    mv "$f.tmp" "$f"
    cat "$f"
}

# wspr_select <url> - the projection. Every output column is aliased to its target name: a
# server-side INSERT ... SELECT matches by position, but naming them is what makes the statement
# readable and what makes a column added to the table in the wrong place fail loudly.
wspr_select() {
    cat <<SQL
SELECT
    c1 AS spot_id,
    toDateTime(c2) AS time,
    c13 AS band,
    -- The file gives megahertz with six decimals, which is hertz. round() on the Float64 is exact
    -- here - 10.140227 MHz needs eight significant digits and a Float64 carries fifteen - and the
    -- clamp is not paranoia: 2026-02 contains nine rows whose frequency is -2 MHz, and the first
    -- version of this expression converted them with toUInt64 and aborted a 3.2 GB insert with
    -- DECIMAL_OVERFLOW 185 million rows in. The column is Int64 so that those rows arrive as the
    -- file wrote them rather than as a zero we invented.
    toInt64(least(9.2e18, greatest(-9.2e18, round(c6 * 1000000)))) AS frequency_hz,
    c7 AS tx_sign,
    c8 AS tx_grid,
    c3 AS rx_sign,
    c4 AS rx_grid,
    -- Int8 columns from Int16 sources. Measured over 2015-06: SNR -42..38, power -23..60, drift
    -- well inside a byte. The clamp is not expected to fire; it is here so that one impossible row
    -- out of twelve billion cannot abort a three-gigabyte insert.
    toInt8(greatest(-128, least(127, c5))) AS snr_db,
    toInt8(greatest(-128, least(127, c9))) AS power_dbm,
    toInt8(greatest(-128, least(127, c10))) AS drift_hz,
    toUInt16(least(65535, c11)) AS distance_km,
    toUInt16(least(65535, c12)) AS azimuth,
    c14 AS version,
    c15 AS code
FROM url('$1', CSV, '$WSPR_STRUCTURE')
SQL
}

# wspr_load_month <YYYY-MM>
# One file, one INSERT, one ledger row. The partition is the month, so a failed load is undone
# exactly - see the DROP PARTITION below and the note in wspr_spots.sql.
wspr_load_month() {
    local m="$1" url bytes qid rows month_start="$1-01"
    url="$WSPR_BASE/wsprspots-$m.csv.gz"

    # Content-Length first, both as a liveness check and for the ledger. An archive that has
    # stopped publishing serves 404 here, which is a skip rather than a failure.
    bytes="$(curl -sSI --fail --max-time 60 -L "$url" 2>/dev/null \
             | awk 'BEGIN{IGNORECASE=1} /^content-length:/{n=$2} END{print n+0}')"
    if [ "${bytes:-0}" = 0 ]; then
        log "$m: not published"; return 0
    fi

    qid="wspr-$m-$(date -u +%s)"
    log "$m: loading $(numfmt --to=iec "$bytes")"
    if ! ch_query "INSERT INTO \`$DB\`.wspr_spots $(wspr_select "$url")" \
            --query_id "$qid" --max_insert_threads 4 --max_threads 4 \
            --min_insert_block_size_rows 1000000 --min_insert_block_size_bytes 1000000000 \
            --max_memory_usage 20000000000; then
        warn "$m: insert failed"
        ch_query "ALTER TABLE \`$DB\`.wspr_spots DROP PARTITION ${m:0:4}${m:5:2}" >/dev/null 2>&1 || true
        return 1
    fi
    rows="$(inserted_rows "$qid")"

    # Zero rows from a file the archive served is the failure this ledger exists to catch, and
    # writing a ledger row for it would hide it forever. Undo and let the next run try again.
    if [ "${rows:-0}" = 0 ]; then
        warn "$m: the insert wrote no rows; not recording it"
        ch_query "ALTER TABLE \`$DB\`.wspr_spots DROP PARTITION ${m:0:4}${m:5:2}" >/dev/null 2>&1 || true
        return 1
    fi

    ch_query "INSERT INTO \`$DB\`.wspr_files (month, file, bytes, rows_loaded)
              VALUES (toDate('$month_start'), 'wsprspots-$m.csv.gz', $bytes, $rows)" >/dev/null
    log "$m: $(printf "%'d" "$rows") rows"
}
