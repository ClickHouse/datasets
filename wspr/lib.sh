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

# The projection, written once against placeholders and rendered two ways.
#
# The fast way is ClickHouse's own CSV reader, straight off the URL. The slow way splits the line
# in SQL, and it exists because WSPRnet escapes a comma inside a field with a backslash and the
# CSV reader does not honour that. Two rows in the whole archive do it - the transmitter
# "WH2XGP\,81" in 2015-11 and the reporter "GM3RXU\," in 2010-10, one line each out of 8.4 and
# 2.6 million - and each one shifts every field after it by one, so the month dies on
# `text "DN07,40,0," is not like Int16` rather than on anything that names the real problem.
#
# Rather than slow down twelve billion rows for two of them, wspr_load_month tries the fast reader
# and falls back to the exact one for a month that will not parse. The fallback also covers a
# transient read, which is the other reason a month fails.
WSPR_PROJECTION='SELECT
    __C1__ AS spot_id,
    toDateTime(__C2__) AS time,
    __C13__ AS band,
    -- The file gives megahertz with six decimals, which is hertz. round() on the Float64 is exact
    -- here - 10.140227 MHz needs eight significant digits and a Float64 carries fifteen - and the
    -- clamp is not paranoia: 2026-02 contains nine rows whose frequency is -2 MHz, and the first
    -- version of this expression converted them with toUInt64 and aborted a 3.2 GB insert with
    -- DECIMAL_OVERFLOW 185 million rows in. The column is Int64 so that those rows arrive as the
    -- file wrote them rather than as a zero we invented.
    toInt64(least(9.2e18, greatest(-9.2e18, round(__C6__ * 1000000)))) AS frequency_hz,
    __C7__ AS tx_sign,
    __C8__ AS tx_grid,
    __C3__ AS rx_sign,
    __C4__ AS rx_grid,
    -- Int8 columns from Int16 sources. Measured over 2015-06: SNR -42..38, power -23..60, drift
    -- well inside a byte. The clamp is not expected to fire; it is here so that one impossible row
    -- out of twelve billion cannot abort a three-gigabyte insert.
    toInt8(greatest(-128, least(127, __C5__))) AS snr_db,
    toInt8(greatest(-128, least(127, __C9__))) AS power_dbm,
    toInt8(greatest(-128, least(127, __C10__))) AS drift_hz,
    toUInt16(least(65535, __C11__)) AS distance_km,
    toUInt16(least(65535, __C12__)) AS azimuth,
    __C14__ AS version,
    __C15__ AS code
FROM __FROM__'

# wspr_select <url> - the fast path: ClickHouse reads the gzipped CSV itself.
wspr_select() {
    local sel="$WSPR_PROJECTION" i
    for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
        sel="${sel//__C${i}__/c$i}"
    done
    printf '%s' "${sel//__FROM__/url(\'$1\', CSV, \'$WSPR_STRUCTURE\')}"
}

# wspr_select_escaped <url> - the exact path: split the line in SQL, honouring the backslash.
#
# \, is turned into \x01 before the split and back again after it, which is the only way to split
# on "a comma that is not escaped" in ClickHouse: RE2 has no lookbehind, so splitByRegexp cannot
# express it. The typed columns become OrZero conversions, because a field that reaches here is a
# string rather than something the CSV reader has already validated.
wspr_select_escaped() {
    local sel="$WSPR_PROJECTION"
    # The integer and float columns need explicit conversion; the string ones do not.
    sel="${sel//__C1__/toUInt64OrZero(f[1])}"
    sel="${sel//__C2__/toUInt32OrZero(f[2])}"
    sel="${sel//__C5__/toInt16OrZero(f[5])}"
    sel="${sel//__C6__/toFloat64OrZero(f[6])}"
    sel="${sel//__C9__/toInt16OrZero(f[9])}"
    sel="${sel//__C10__/toInt16OrZero(f[10])}"
    sel="${sel//__C11__/toUInt32OrZero(f[11])}"
    sel="${sel//__C12__/toUInt32OrZero(f[12])}"
    sel="${sel//__C13__/toInt16OrZero(f[13])}"
    sel="${sel//__C15__/toInt8OrZero(f[15])}"
    local i
    for i in 3 4 7 8 14; do sel="${sel//__C${i}__/f[$i]}"; done
    sel="WITH arrayMap(x -> replaceAll(x, '\x01', ','), splitByChar(',', replaceAll(line, '\\,', '\x01'))) AS f
$sel"
    # 15 fields exactly: a line that is still the wrong shape after the unescaping is not a row we
    # know how to read, and silently keeping a shifted one is worse than losing it loudly.
    printf '%s' "${sel//__FROM__/url(\'$1\', LineAsString) WHERE length(f) = 15}"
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

    local settings=(--max_insert_threads 4 --max_threads 4
                    --min_insert_block_size_rows 1000000 --min_insert_block_size_bytes 1000000000
                    --max_memory_usage 20000000000)
    qid="wspr-$m-$(date -u +%s)"
    log "$m: loading $(numfmt --to=iec "$bytes")"
    if ! ch_query "INSERT INTO \`$DB\`.wspr_spots $(wspr_select "$url")" \
            --query_id "$qid" "${settings[@]}"; then
        # Whatever went wrong, the rows already committed have to go before anything is tried
        # again - the partition is the month, so this is exact. See wspr_spots.sql.
        ch_query "ALTER TABLE \`$DB\`.wspr_spots DROP PARTITION ${m:0:4}${m:5:2}" >/dev/null 2>&1 || true
        # One retry, with the parser that honours a backslash-escaped comma. Two months of the
        # archive need it and nothing says which until the fast reader trips over them; the same
        # retry also covers a read that simply dropped.
        log "$m: the CSV reader would not take this month; re-reading with the escape-aware parser"
        qid="wspr-$m-esc-$(date -u +%s)"
        if ! ch_query "INSERT INTO \`$DB\`.wspr_spots $(wspr_select_escaped "$url")" \
                --query_id "$qid" "${settings[@]}"; then
            warn "$m: insert failed"
            ch_query "ALTER TABLE \`$DB\`.wspr_spots DROP PARTITION ${m:0:4}${m:5:2}" >/dev/null 2>&1 || true
            return 1
        fi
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
