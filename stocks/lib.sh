# Andy Pavlo's stock market data, collected at CMU (and Brown before that) for research on penny
# stocks: https://www.cs.cmu.edu/~pavlo/datasets/stocks/
#
# Two collections, both static and both long finished. The interday history is one gzipped tar of
# 7,084 per-symbol CSVs, last written in February 2008. The intraday quotes are twelve zips, three
# per year for 2008-2011, split by the first letter of the symbol. Together they are about 425 MB
# packed and 43 million rows.
#
# Nothing is unpacked. clickhouse-local reads a glob *inside* an archive - `file('x.zip :: *.csv')` -
# and its `_file` virtual column carries the member name, which is where the symbol lives. So each
# archive is one INSERT covering thousands of symbols, and the 637 MB the history tar expands to
# never touches the disk. The issue that asked for this dataset ran 7,084 separate inserts.
#
# `_file` is `history/A.csv` inside the tar and `AABB.csv` inside the zips, so the symbol is taken
# with a basename-aware extract rather than by trimming a fixed prefix.

STOCKS_BASE="https://db.cs.cmu.edu/files/data/stocks"
STOCKS_PENNY_BASE="https://db.cs.cmu.edu/files/data/pennystocks"
STOCKS_PENNY_YEARS="2008 2009 2010 2011"
STOCKS_PENNY_CHUNKS="A_to_G H_to_P Q_to_Z"
STOCKS_SYMBOL="extract(_file, '([^/]+)\\\\.csv\$')"

# Every history CSV opens with exactly two comment lines - the company name, and a column header
# that forgets to mention `volume` - and has none after them. Checked across all 7,084, so skipping
# two lines is safe and needs no filter that could also drop a real row.
STOCKS_HISTORY_SKIP=2

# stocks_fetch <url> <local name> -> the name, through the raw mirror so a rerun does not go back
# to CMU. Only the name: clickhouse-local resolves file() against the process directory, and every
# loader below runs from WORK_DIR, so a bare name is what its queries want.
stocks_fetch() {
    local url="$1" name="$2"
    fetch_raw "$url" "$WORK_DIR/$name" "$(r2_raw_prefix "$name")" >&2
    echo "$name"
}

# stocks_load_daily <table>
# Prices are read as Decimal32(3) straight from the text: they are published in thousandths, and a
# float would make 49.562 into something that is not 49.562.
stocks_load_daily() {
    cd "$WORK_DIR"
    local t="$1" f s
    f="$(stocks_fetch "$STOCKS_BASE/history.tar.gz" history.tar.gz)"
    s="$(create_staging "$t")"
    # One row of AGN.csv is dated 0000-00-00, which is no date at all. It parses to the start of the
    # Date range and is left there rather than dropped, so the row count still matches the source.
    ch_insert_local "$s" "
        SELECT $STOCKS_SYMBOL AS symbol,
               c1 AS date, c2 AS price, c3 AS volume, c4 AS open, c5 AS low, c6 AS high
        FROM file('history.tar.gz :: history/*.csv', CSV,
            'c1 Date, c2 Decimal32(3), c3 UInt32, c4 Decimal32(3), c5 Decimal32(3), c6 Decimal32(3)')" \
        --input_format_csv_skip_first_lines "$STOCKS_HISTORY_SKIP"
    replace_from_staging "$t" "$s"
}

# stocks_load_symbols <table>
# history.txt is `SYMBOL, Company Name`, and 297 of the names have a comma in them and no quotes
# around them, so this is not CSV. Read the line whole and cut at the first comma.
stocks_load_symbols() {
    cd "$WORK_DIR"
    local t="$1" f s
    f="$(stocks_fetch "$STOCKS_BASE/history.txt" history.txt)"
    s="$(create_staging "$t")"
    ch_insert_local "$s" "
        SELECT extract(line, '^([^,]+),') AS symbol,
               trimLeft(replaceRegexpOne(line, '^[^,]+,', '')) AS name
        FROM file('history.txt', LineAsString, 'line String')
        WHERE line NOT LIKE '#%' AND line != ''"
    replace_from_staging "$t" "$s"
}

# stocks_load_listings <table>
# Five market lists of `"Company Name",SYMBOL`, one comment line each. The page calls them
# tab-delimited; they are not, and the symbol counts it prints for them are right.
#
# Read a line at a time rather than as CSV, because they are not quite CSV: nasdaq and pinksheets
# put a trailing comma on every line, and one company - Pennexx Foods, whose registered name
# contains quotation marks - is written with backslashes that close the quoting early and split the
# name across two fields. The symbol is the last comma-separated token on the line either way, so
# take that and treat whatever precedes it as the name. Twenty-seven nasdaq symbols have no name at
# all in the source; they come through empty rather than shifted.
stocks_load_listings() {
    cd "$WORK_DIR"
    local t="$1" s m f
    s="$(create_staging "$t")"
    for m in nyse amex nasdaq otcbb pinksheets; do
        f="$(stocks_fetch "$STOCKS_BASE/stocks_$m.csv" "stocks_$m.csv")"
        ch_insert_local "$s" "
            SELECT '$m' AS market,
                   extract(line, ',([^,]+),?\$') AS symbol,
                   trim(BOTH ' ' FROM replaceAll(replaceAll(
                       replaceRegexpOne(line, ',[^,]+,?\$', ''), '\\\\', ''), '\"', '')) AS name
            FROM file('$f', LineAsString, 'line String')
            WHERE line NOT LIKE '#%' AND line != ''"
        log "$m: $(ch_query "SELECT count() FROM \`$DB\`.\`$s\` WHERE market = '$m'") symbols"
    done
    replace_from_staging "$t" "$s"
}

# stocks_load_intraday_symbols <table>
# Not CSV either: one row every year is `"PNNX",""Pennexx Foods, Inc"",...` - a company whose name
# contains quotation marks, wrapped in another pair without escaping them. The three fields after
# the name are fixed in shape, so anchoring on them takes the name whole however it is quoted.
stocks_load_intraday_symbols() {
    cd "$WORK_DIR"
    local t="$1" s y f
    s="$(create_staging "$t")"
    for y in $STOCKS_PENNY_YEARS; do
        f="$(stocks_fetch "$STOCKS_PENNY_BASE/$y/symbols.csv" "penny_${y}_symbols.csv")"
        ch_insert_local "$s" "
            SELECT
                toUInt16($y) AS year,
                extract(line, '^\"([^\"]*)\"') AS symbol,
                trim(BOTH '\"' FROM extract(line, '^\"[^\"]*\",(.*),\"[0-9]+\",\"[^\"]*\",\"[^\"]*\"\$')) AS name,
                toUInt32OrZero(extract(line, '\"([0-9]+)\",\"[^\"]*\",\"[^\"]*\"\$')) AS quotes,
                parseDateTimeBestEffortOrZero(extract(line, '\"([^\"]*)\",\"[^\"]*\"\$'), 'America/New_York') AS first_seen,
                parseDateTimeBestEffortOrZero(extract(line, '\"([^\"]*)\"\$'), 'America/New_York') AS last_seen
            FROM file('$f', LineAsString, 'line String')
            WHERE line NOT LIKE '##%' AND line NOT LIKE '\"SYMBOL\"%' AND line != ''"
        log "$y: $(ch_query "SELECT count() FROM \`$DB\`.\`$s\` WHERE year = $y") symbols, $(ch_query "SELECT sum(quotes) FROM \`$DB\`.\`$s\` WHERE year = $y") quotes expected"
    done
    replace_from_staging "$t" "$s"
}

# stocks_load_intraday <table>
# Twelve zips, each a few thousand CSVs with no header and no comments, read where they lie.
stocks_load_intraday() {
    cd "$WORK_DIR"
    local t="$1" s y c f
    s="$(create_staging "$t")"
    for y in $STOCKS_PENNY_YEARS; do
        for c in $STOCKS_PENNY_CHUNKS; do
            f="$(stocks_fetch "$STOCKS_PENNY_BASE/$y/$c.zip" "penny_${y}_${c}.zip")"
            ch_insert_local "$s" "
                SELECT $STOCKS_SYMBOL AS symbol,
                       c1 AS time, c2 AS price, c3 AS volume,
                       c4 AS ask, c5 AS ask_size, c6 AS bid, c7 AS bid_size
                FROM file('$f :: *.csv', CSV,
                    'c1 DateTime(\'America/New_York\'), c2 Decimal64(3), c3 UInt32,
                     c4 Decimal64(3), c5 UInt32, c6 Decimal64(3), c7 UInt32')"
            log "$y $c: $(ch_query "SELECT count() FROM \`$DB\`.\`$s\`") quotes so far"
        done
    done
    replace_from_staging "$t" "$s"
}
