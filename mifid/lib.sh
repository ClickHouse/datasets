# Trades on European exchanges from the delayed files of MiFIR Article 13. See README.md.
#
# The table is its own ledger: (feed, file_time) names the source file of every row, and a file is
# downloaded only if the table has no row of it. That makes half a file look like a whole one, so the
# batch being inserted is written to $STATE_DIR/inflight first, and the next run deletes what a run
# that died has left of it.
# Files without a single trade leave no row; they are listed in $STATE_DIR/empty.tsv.

SPOOL="$STATE_DIR/spool"
EMPTY="$STATE_DIR/empty.tsv"

COLUMNS="date, isin, time, price, missing_price, price_currency, price_notation, quantity, notional_amount, notional_currency,
    measurement_quantity, measurement_unit, venue, feed, file_time, publication_time, publication_venue, trading_system,
    transaction_id, flags"

# Where a row came from, out of the path .../<feed>/<YYYYMMDDHHMM>.<ext>
FILE_COLUMNS="extract(_path, '([^/]+)/[^/]+\$') AS feed,
    parseDateTime(extract(_file, '^([0-9]{12})'), '%Y%m%d%H%i', 'UTC') AS file_time, toDate(file_time) AS date"

# Every field is read as a String and converted here. An empty one means "not published", which is
# NULL and not zero; one that is there and does not parse is an error, not a default.
num()  { echo "if($1 IN ('', 'N/A'), NULL, toDecimal128($1, 10))"; }
ts()   { echo "parseDateTime64BestEffort($1, 9, 'UTC')"; }
tsn()  { echo "if($1 = '', NULL, parseDateTime64BestEffort($1, 9, 'UTC'))"; }
list() { echo "arrayFilter(x -> x NOT IN ('', '---'), splitByRegexp('[, ]+', $1))"; }

# The fields of RTS 1 (shares) and of RTS 2 (bonds, derivatives) in the order of the regulation.
RTS1="c1 String, c2 String, c3 String, c4 String, c5 String, c6 String, c7 String, c8 String, c9 String,
    c10 String, c11 String, c12 String, c13 String"
RTS2="$RTS1, c14 String, c15 String, c16 String, c17 String, c18 String, c19 String, c20 String"

# mifid_select <kind> <glob> [<delimiter>] - the SELECT for clickhouse local that turns files into table rows.
mifid_select() {
    local glob="$2" delimiter="${3:-,}"
    case "$1" in
        # EEX files hold a few stubs marked "pretrade", without an instrument, a price or a venue.
        dbag) echo "SELECT $FILE_COLUMNS, instrumentIdentificationCode AS isin, $(ts tradingDateAndTime) AS time,
                $(num s.price) AS price, missingPrice AS missing_price, priceCurrency AS price_currency,
                priceNotation AS price_notation, $(num s.quantity) AS quantity,
                $(num notionalAmount) AS notional_amount, notionalCurrency AS notional_currency,
                $(num quantityInMeasurementUnit) AS measurement_quantity,
                notationOfTheQuantityInMeasurementUnit AS measurement_unit, venueOfExecution AS venue,
                $(tsn publicationDateAndTime) AS publication_time, venueOfPublication AS publication_venue,
                tradingSystem AS trading_system, transactionIdentificationCode AS transaction_id,
                $(list s.flags) AS flags
            FROM file('$glob', JSONEachRow, 'messageId String, instrumentIdentificationCode String,
                tradingDateAndTime String, price String, missingPrice String, priceCurrency String, priceNotation String,
                quantity String, notionalAmount String, notionalCurrency String, quantityInMeasurementUnit String,
                notationOfTheQuantityInMeasurementUnit String, venueOfExecution String, publicationDateAndTime String,
                venueOfPublication String, tradingSystem String, transactionIdentificationCode String, flags String') AS s
            WHERE NOT (messageId = 'pretrade' AND instrumentIdentificationCode = '')" ;;
        # Thirteen fields: with the reason for a missing price after the price. Nasdaq's files begin with a
        # line that says "sep=;", which is one field.
        rts1) echo "SELECT $FILE_COLUMNS, c2 AS isin, $(ts c1) AS time, $(num c3) AS price, c4 AS missing_price,
                c5 AS price_currency, c6 AS price_notation, $(num c7) AS quantity, NULL AS notional_amount,
                '' AS notional_currency, NULL AS measurement_quantity, '' AS measurement_unit, c8 AS venue,
                $(tsn c10) AS publication_time, c11 AS publication_venue, c9 AS trading_system,
                c12 AS transaction_id, $(list c13) AS flags
            FROM file('$glob', CSV, '$RTS1') WHERE match(c1, '^[0-9]')
            SETTINGS format_csv_delimiter = '$delimiter',
                input_format_csv_allow_variable_number_of_columns = $([ "$delimiter" = ';' ] && echo 1 || echo 0)" ;;
        # Nasdaq's APA leaves out the trading system, so its nineteenth field is the last one.
        rts2) echo "SELECT $FILE_COLUMNS, c2 AS isin, $(ts c1) AS time, $(num c3) AS price, c4 AS missing_price,
                c5 AS price_currency, c6 AS price_notation, $(num c7) AS quantity, $(num c10) AS notional_amount,
                c11 AS notional_currency, $(num c8) AS measurement_quantity, if(c9 = 'N/A', '', c9) AS measurement_unit,
                c12 AS venue, $(tsn c14) AS publication_time, c15 AS publication_venue,
                if(feed = 'NASDAQ_APA', '', c19) AS trading_system, c16 AS transaction_id, $(list c18) AS flags
            FROM file('$glob', CSV, '$RTS2') WHERE match(c1, '^[0-9]')
            SETTINGS format_csv_delimiter = ';', input_format_csv_allow_variable_number_of_columns = 1" ;;
        # Cboe's own order books: the same without the reason.
        cboe) echo "SELECT $FILE_COLUMNS, c2 AS isin, $(ts c1) AS time, $(num c3) AS price, '' AS missing_price,
                c4 AS price_currency, c5 AS price_notation, $(num c6) AS quantity, NULL AS notional_amount,
                '' AS notional_currency, NULL AS measurement_quantity, '' AS measurement_unit, c7 AS venue,
                $(tsn c9) AS publication_time, c10 AS publication_venue, c8 AS trading_system,
                c11 AS transaction_id, $(list c12) AS flags
            FROM file('$glob', CSV, '${RTS1%, c13 String}') WHERE match(c1, '^[0-9]')" ;;
        # gettex publishes five fields, and a time without a date.
        gettex) echo "SELECT $FILE_COLUMNS, c1 AS isin, $(ts "toString(date) || ' ' || c2") AS time, $(num c4) AS price,
                '' AS missing_price, c3 AS price_currency, 'MONE' AS price_notation, $(num c5) AS quantity,
                NULL AS notional_amount, '' AS notional_currency, NULL AS measurement_quantity, '' AS measurement_unit,
                extract(feed, '_(.*)') AS venue, NULL AS publication_time, '' AS publication_venue,
                '' AS trading_system, '' AS transaction_id, [] AS flags
            FROM file('$glob', CSV, 'c1 String, c2 String, c3 String, c4 String, c5 String')" ;;
    esac
}

# mifid_layouts - Nasdaq's fields are read by position, so a changed header must stop the load.
NASDAQ_RTS1="Trading date and time;Instrument identification code;Price;Missing Price;Price currency;Price notation;Quantity;Venue of execution;Trading system;Publication date and time;Venue of publication;Transaction identification code;Flags"
NASDAQ_RTS2="Trading date and time;Instrument identification code;Price;Missing Price;Price currency;Price notation;Quantity;Quantity in measurement unit;Notation of quantity in measurement unit;Notional amount;Notional currency;Venue of execution;Third-country trading venue of execution;Publication date and time;Venue of publication;Transaction identification code;Transaction to be cleared;Flags;"
mifid_check_headers() { # <kind> <file>...
    local kind="$1" expected bad; shift
    [ "$kind" = rts1 ] && expected="$NASDAQ_RTS1" || expected="$NASDAQ_RTS2"
    bad="$(grep -h '^Trading date' "$@" | tr -d '\r' | sort -u | grep -vF "$expected" | head -1 || true)"
    [ -z "$bad" ] || die "Nasdaq changed the layout of its files: $bad"
}

# mifid_files <path>... - "feed<TAB>YYYYMMDDHHMM" of each file.
mifid_files() { printf '%s\n' "$@" | sed -E 's|.*/([^/]+)/([0-9]{12})\..*|\1\t\2|' | sort -u; }

# mifid_undo - deletes what an insert that did not finish has left in the table. The files are still
# in the spool, because they are removed after the insert.
mifid_undo() {
    [ -s "$STATE_DIR/inflight" ] || return 0
    local files days
    files="$(awk '{printf "%s(\047%s\047, parseDateTime(\047%s\047, \047%%Y%%m%%d%%H%%i\047, \047UTC\047))", s, $1, $2; s = ", "}' "$STATE_DIR/inflight")"
    days="$(cut -f2 "$STATE_DIR/inflight" | cut -c1-8 | sort -u | awk '{printf "%stoDate(\047%s-%s-%s\047)", s, substr($1,1,4), substr($1,5,2), substr($1,7,2); s = ", "}')"
    log "removing what is left of an unfinished insert: $(wc -l < "$STATE_DIR/inflight") files"
    ch_query "ALTER TABLE \`$DB\`.mifid_trades DELETE WHERE date IN ($days) AND (feed, file_time) IN ($files) SETTINGS mutations_sync = 2" || return 1
    rm -f "$STATE_DIR/inflight"
}

# mifid_load <kind> <day> <delimiter> <feed>...   loads one day of these feeds out of the spool.
mifid_load() {
    local kind="$1" day="$2" delimiter="$3"; shift 3
    local feed files=() f
    for feed in "$@"; do
        for f in "$SPOOL/$feed/$day"????.*; do
            case "$f" in *.tmp) ;; *) [ ! -e "$f" ] || files+=("$f") ;; esac
        done
    done
    [ ${#files[@]} -gt 0 ] || return 0
    case "$1" in NASDAQ_*) mifid_check_headers "$kind" "${files[@]}" ;; esac

    local paths select expected loaded qid
    paths="$(IFS=,; echo "$*")"; [ $# = 1 ] || paths="{$paths}"
    select="$(mifid_select "$kind" "$SPOOL/$paths/${day}*.{json.gz,csv,csv.gz}" "$delimiter")"
    local options=(--engine_file_skip_empty_files 1 --max_memory_usage 20000000000)
    expected="$(ch_local "${options[@]}" --query "SELECT count() FROM ($select)")" || return 1
    if [ "$expected" != 0 ]; then
        qid="mifid-$1-$day-$(date -u +%s)"
        mifid_files "${files[@]}" > "$STATE_DIR/inflight.tmp"
        mv "$STATE_DIR/inflight.tmp" "$STATE_DIR/inflight"
        local CH_INSERT_ARGS=(--max_insert_block_size 5000000 --min_insert_block_size_rows 5000000 --min_insert_block_size_bytes 2000000000)
        if ! INSERT_QUERY_ID="$qid" ch_insert_local mifid_trades "SELECT $COLUMNS FROM ($select)" "${options[@]}"; then
            warn "$1 $day: the insert failed"; mifid_undo; return 1
        fi
        loaded="$(inserted_rows "$qid")"
        if [ "$loaded" != "$expected" ]; then
            warn "$1 $day: $loaded of $expected rows reached the table; undoing"
            mifid_undo; return 1
        fi
        rm -f "$STATE_DIR/inflight"
    fi
    # What left no row is remembered as empty, so that it is not downloaded again.
    mifid_files "${files[@]}" > "$WORK_DIR/batch.tsv"
    mifid_done "$day" > "$WORK_DIR/loaded.tsv"
    sort -u "$WORK_DIR/loaded.tsv" | comm -23 "$WORK_DIR/batch.tsv" - >> "$EMPTY"
    rm -f "${files[@]}"
    log "$1 $day: ${#files[@]} files, $expected trades"
}

# mifid_done <first day> - the files the table has, from that day on.
mifid_done() {
    ch_query "SELECT DISTINCT feed, formatDateTime(file_time, '%Y%m%d%H%i') FROM \`$DB\`.mifid_trades
              WHERE date >= toDate(parseDateTime('$1', '%Y%m%d')) FORMAT TSV"
}

# mifid_load_spool - everything the collector has downloaded.
mifid_load_spool() {
    local day feed rc=0
    mifid_undo || return 1
    for day in $(find "$SPOOL" -type f ! -name '*.tmp' -printf '%f\n' | cut -c1-8 | sort -u); do
        for feed in DETR DFRA DXSC DGAT DEUR DEEX DPOW; do mifid_load dbag "$day" , "$feed" || rc=1; done
        mifid_load rts1 "$day" ';' NASDAQ_EQUITY NASDAQ_ETP NASDAQ_BALTIC_EQUITY NASDAQ_SPOTLIGHT || rc=1
        mifid_load rts2 "$day" ';' NASDAQ_FIXED_INCOME NASDAQ_DERIVATIVES NASDAQ_BALTIC_FIXED_INCOME NASDAQ_APA || rc=1
        mifid_load cboe "$day" , CBOE_CEUX CBOE_BATE CBOE_CHIX || rc=1
        mifid_load rts1 "$day" , CBOE_CAPA CBOE_BOTC || rc=1
        mifid_load gettex "$day" , GETTEX_MUNC GETTEX_MUND || rc=1
    done
    return $rc
}
