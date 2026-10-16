# The Reverse Beacon Network's daily spot archive: https://data.reversebeacon.net/rbn_history/
#
# One zip per day, named YYYYMMDD.zip, holding one CSV. Anonymous, and that is the whole of the
# access story except for two traps:
#
#   * The directory listing returns 403 and the files return 200. There is nothing to enumerate, so
#     the loader generates dates from the first day forward and treats 404 as "not published".
#   * Both 403 unless the request carries a browser User-Agent. The default curl agent gets 403 on
#     the files too, which looks exactly like the data not being there.
#
# Coverage was binary-searched: 2009-02-20 is 404 and 2009-02-21 is 200, so the archive begins the
# day RBN did. It runs to yesterday - this is the dataset that is current where WSPR's has stopped.
#
# Size, from three sampled days in each year: about 22 GB compressed over 6,400 days, so roughly
# 1.5-2 billion rows. A quiet day in 2024 was 5.34 MB and 526,742 rows; a contest weekend is several
# times that.

RBN_BASE="${RBN_BASE:-https://data.reversebeacon.net/rbn_history}"
RBN_FIRST_DAY="${RBN_FIRST_DAY:-2009-02-21}"
RBN_JOBS="${RBN_JOBS:-4}"
# -A: see above. --fail so a 404 is an error rather than an HTML page written to the zip.
RBN_CURL=(curl -sS --fail --retry 5 --retry-delay 3 --max-time 300 -L
          -A "Mozilla/5.0 (compatible; ClickHouse public datasets; +https://data.clickhouse.com)")

# rbn_months - every YYYYMM from the first day to this month, oldest first.
#
# One `date` call and a seq, not one per day: generating 6,400 days with date_add was 180,000
# processes in the dataset this pattern came from, and it dominated the run.
rbn_months() {
    local first="${RBN_FIRST_DAY:0:7}" now
    now="$(date -u +%Y-%m)"
    python3 -c "
import sys
y, m = map(int, '$first'.split('-'))
ty, tm = map(int, '$now'.split('-'))
while (y, m) <= (ty, tm):
    print('%04d%02d' % (y, m))
    m += 1
    if m == 13: y, m = y + 1, 1"
}

# rbn_days <YYYYMM> - every day of that month that is not in the future and not before the archive.
rbn_days() {
    local ym="$1" y="${1:0:4}" mo="${1:4:2}" last d
    last="$(date -u -d "$y-$mo-01 +1 month -1 day" +%d)"
    for d in $(seq -w 1 "$last"); do
        local day="$y-$mo-$d"
        [[ "$day" < "$RBN_FIRST_DAY" ]] && continue
        [[ "$day" > "$(date -u +%F)" ]] && continue
        printf '%s\n' "$y$mo$d"
    done
}

# The parse. Two layouts, and the loader has to read both.
#
#   2009-02-21 .. 2010-12-31   11 fields, no header, timestamps sometimes carrying a "+00"
#   2011-01-01 .. today        13 fields, with a header, and `speed` and `tx_mode` appended
#
# The change is exactly at the year boundary - 2010-12-31 is 11 fields and 2011-01-01 is 13, both
# checked - and the first eleven fields are identical in both, so the only branch needed is on the
# two that were added. Where the old files did not say, tx_mode is '' and speed_wpm is 0: those
# years were CW skimmers and nothing else, but '' is what the file said and 'CW' would be a guess.
#
# The file has a header on one era and a footer on most days of the other - "(402741 rows)" - so
# the number of fields varies within a single file. Reading the lines as LineAsString and splitting
# in SQL does not care, which is the same reason rir_delegations does it; a declared column list
# would choke on both.
#
# No quoting anywhere in the files (checked: zero double quotes in a day of 526,742 rows), and
# callsigns contain '/' but never ',', so splitByChar is exact.
#
# Every output column is aliased to its target name: ch_insert_local moves rows as FORMAT Native,
# which matches columns by *name*, and an unaliased expression matches nothing and inserts silently.
rbn_select() {
    cat <<'SQL'
WITH splitByChar(',', line) AS f, length(f) AS n
SELECT
    -- parseDateTimeBestEffort reads both "2009-02-25 00:00:23+00" and "2024-01-15 23:59:59".
    parseDateTimeBestEffort(f[11]) AS time,
    f[5] AS band,
    toFloat32OrZero(f[4]) AS frequency_khz,
    f[6] AS tx_call,
    f[7] AS tx_prefix,
    f[8] AS tx_continent,
    f[1] AS rx_call,
    f[2] AS rx_prefix,
    f[3] AS rx_continent,
    f[9] AS spot_type,
    if(n = 13, f[13], '') AS tx_mode,
    toInt16OrZero(f[10]) AS snr_db,
    if(n = 13, toUInt16OrZero(f[12]), 0) AS speed_wpm
FROM file('__GLOB__', LineAsString)
-- The field count excludes the "(N rows)" footer, which has one; f[1] != 'callsign' the header.
WHERE n IN (11, 13) AND f[1] != 'callsign'
SQL
}

# rbn_ledger_days <YYYYMM> - the days of that month already loaded, as YYYYMMDD.
rbn_ledger_days() {
    ch_query "SELECT arrayStringConcat(arrayMap(d -> formatDateTime(d, '%Y%m%d'), days), ' ')
              FROM \`$DB\`.rbn_files FINAL
              WHERE month = toDate('${1:0:4}-${1:4:2}-01')" 2>/dev/null || true
}

# rbn_load_unit <YYYYMM>
# Loads only the days the ledger does not already have, and appends them. See rir_delegations for
# why this is a difference rather than a reload: the current month gains a file every morning.
rbn_load_unit() {
    local ym="$1" dir day have fetched=() n bytes=0 src_rows=0
    local month_start="${ym:0:4}-${ym:4:2}-01"
    have="$(rbn_ledger_days "$ym")"
    dir="$WORK_DIR/$ym"; rm -rf "$dir"; mkdir -p "$dir"

    for day in $(rbn_days "$ym"); do
        [[ " $have " == *" $day "* ]] && continue
        if ! "${RBN_CURL[@]}" "$RBN_BASE/$day.zip" -o "$dir/$day.zip" 2>/dev/null; then
            # 404 is the normal answer for a day the archive never had - RBN has gaps where
            # skimmers or the collector were down - so this is not warned about.
            rm -f "$dir/$day.zip"; continue
        fi
        bytes=$((bytes + $(stat -c %s "$dir/$day.zip")))
        if ! unzip -p "$dir/$day.zip" > "$dir/$day.csv" 2>/dev/null; then
            warn "$ym: $day did not unzip"; rm -f "$dir/$day.zip" "$dir/$day.csv"; continue
        fi
        rm -f "$dir/$day.zip"
        # RBN's own row count, from the footer the generator writes. A third counter, and the only
        # one that does not come from us - see rbn_files.sql.
        local claimed
        claimed="$(tail -1 "$dir/$day.csv" | sed -nE 's/^\(([0-9]+) rows\)$/\1/p')"
        src_rows=$((src_rows + ${claimed:-0}))
        fetched+=("$day")
    done

    n=${#fetched[@]}
    [ "$n" -gt 0 ] || { rm -rf "$dir"; return 0; }

    local qid="rbn-$ym-$(date -u +%s)"
    local sel; sel="$(rbn_select | sed "s#__GLOB__#$dir/*.csv#")"
    if ! INSERT_QUERY_ID="$qid" ch_insert_local rbn_spots "$sel"; then
        warn "$ym: insert failed"
        drop_parts_of rbn_spots "$qid"
        rm -rf "$dir"; return 1
    fi
    local rows; rows="$(inserted_rows "$qid")"
    if [ "${rows:-0}" = 0 ]; then
        warn "$ym: the insert wrote no rows from $n file(s); not recording it"
        drop_parts_of rbn_spots "$qid"
        rm -rf "$dir"; return 1
    fi

    # The ledger row is rewritten whole: previous days plus the ones just loaded. ReplacingMergeTree
    # on month keeps the newest. arraySort(arrayDistinct(...)) because a day fetched twice must not
    # be counted twice - the reconciliation this table exists for would stop meaning anything.
    local prev_rows prev_bytes prev_src days_sql d
    prev_rows="$(ch_query "SELECT rows_loaded FROM \`$DB\`.rbn_files FINAL WHERE month = toDate('$month_start')" 2>/dev/null)"
    prev_bytes="$(ch_query "SELECT bytes FROM \`$DB\`.rbn_files FINAL WHERE month = toDate('$month_start')" 2>/dev/null)"
    prev_src="$(ch_query "SELECT source_rows FROM \`$DB\`.rbn_files FINAL WHERE month = toDate('$month_start')" 2>/dev/null)"
    days_sql=""
    for d in "${fetched[@]}" $have; do
        [ -n "$d" ] || continue
        days_sql="$days_sql${days_sql:+, }toDate('${d:0:4}-${d:4:2}-${d:6:2}')"
    done
    ch_query "INSERT INTO \`$DB\`.rbn_files (month, days, bytes, source_rows, rows_loaded)
              SELECT toDate('$month_start'), arraySort(arrayDistinct([$days_sql])),
                     ${prev_bytes:-0} + $bytes, ${prev_src:-0} + $src_rows, ${prev_rows:-0} + $rows" >/dev/null
    rm -rf "$dir"
    log "$ym: $n new day(s), $(printf "%'d" "$rows") rows"
}
