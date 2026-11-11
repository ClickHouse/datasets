# The Bureau of Economic Analysis: the national accounts of the United States.
#
# https://apps.bea.gov/national/Release/TXT/ - five flat files, 85 MB, no key and no
# registration. The NIPA tables as BEA publishes them for machines: one file per frequency, plus
# the two registers that say what a series code means and which published table it appears on.
#
# BEA's documented route is its API, which needs a free key. These files need nothing, carry the
# same numbers, and are what the agency's own interactive tables are built from.
#
#   NipaDataA.txt       annual, from 1929
#   NipaDataQ.txt       quarterly, from 1947
#   NipaDataM.txt       monthly, from 1959
#   SeriesRegister.txt  10,750 series: label, metric, calculation, table lines, parent
#   TablesRegister.txt  the published table numbers everyone cites
#
# ## The thousands separators
#
# The values are quoted and formatted: "105,322", not 105322. A CSV reader strips the quotes and
# leaves the commas, so a float conversion returns NULL for every value above a thousand - which
# is most of the national accounts - and leaves a table that is correct for the small numbers and
# empty for the large ones. extract/observations.sql takes them off before converting.
#
# ## Not loaded: the regional accounts
#
# BEA also publishes state and county personal income and GDP as about 220 MB of zips under
# https://apps.bea.gov/regional/zip/, equally key-free. They are a different shape - one column
# per year, which has to be unpivoted - and are not here yet.

BEA_BASE="${BEA_BASE:-https://apps.bea.gov/national/Release/TXT}"
BEA_UA="${BEA_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"

bea_fetch() {
    local f="$1" p="$WORK_DIR/$1"
    curl -fsSL --max-time 900 --retry 5 --retry-delay 10 --retry-all-errors -A "$BEA_UA" \
         -o "$p.tmp" "$BEA_BASE/$f" || die "could not download $f"
    # BEA answers a wrong path with a 200 and its own error page, so size is the only check that
    # distinguishes a missing file from a present one.
    [ "$(stat -c %s "$p.tmp")" -gt 20000 ] || { rm -f "$p.tmp"; die "$f: the download is too small to be the file"; }
    mv "$p.tmp" "$p"
    printf '%s\n' "$p"
}

# bea_local_load <table> <query>
#
# full_load runs its SELECT on the writer, which cannot see a file in this machine's state
# directory - "failed to determine attributes for the specified path: Permission denied". These
# files are parsed by clickhouse local and streamed over, so the local equivalent of full_load
# is spelled out here.
bea_local_load() {
    local t="$1" q="$2" s
    s="$(create_staging "$t")"
    ch_insert_local "$s" "$q" --max_memory_usage 20000000000 || die "$t did not load"
    replace_from_staging "$t" "$s"
}

# bea_query <extract> <file> [freq]
bea_query() {
    sed -e "s|__FILE__|$2|g" -e "s|__FREQ__|${3:-}|g" "$DATASET_DIR/extract/$1.sql"
}

bea_run() {
    local f obs ser p
    create_tables

    obs="$(create_staging bea_observations)"
    for f in A Q M; do
        p="$(bea_fetch "NipaData$f.txt")"
        ch_insert_local "$obs" "$(bea_query observations "$p" "$f")" --max_memory_usage 20000000000 \
            || die "NipaData$f.txt did not load"
        log "NipaData$f.txt: $(printf "%'d" "$(ch_query "SELECT count() FROM \`$DB\`.\`$obs\` WHERE freq = '$f'")") observations"
        rm -f "$p"
    done
    replace_from_staging bea_observations "$obs"

    ser="$(bea_fetch SeriesRegister.txt)"
    bea_local_load bea_series "$(bea_query series "$ser")"
    bea_local_load bea_table_lines "$(bea_query table_lines "$ser")"
    rm -f "$ser"

    p="$(bea_fetch TablesRegister.txt)"
    bea_local_load bea_tables "$(bea_query tables "$p")"
    rm -f "$p"

    log "done: $(table_rows bea_observations) observations, $(table_rows bea_series) series, $(table_rows bea_tables) tables"
}
