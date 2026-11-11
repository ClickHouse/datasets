# Eurostat: the whole of the European statistical system's dissemination database.
#
# https://ec.europa.eu/eurostat/api/dissemination/ - about 8,150 datasets, each a gzipped TSV,
# roughly three gigabytes compressed. National accounts, prices, employment, trade, energy,
# agriculture, health, transport, education, migration, crime, research and the environment, for
# the EU, its members, the candidates, EFTA and a long tail of partners.
#
# Licence: reuse "for commercial or non-commercial purposes is authorised provided the source is
# acknowledged", under the Commission Decision of 12 December 2011 (2011/833/EU). Quoted from
# https://ec.europa.eu/eurostat/web/main/help/copyright-notice, checked 2026-11-11.
#
# ## The shape of the source
#
# Each dataset is a dense matrix. The first cell of the header is the dimension names joined with
# commas and ending `\TIME_PERIOD`; the rest of the header is the periods. Each line is then one
# series - its dimension values, comma-separated - and one cell per period. A cell is a value and
# a flag separated by a space, and ':' means "not available".
#
#   freq,unit,na_item,geo\TIME_PERIOD   1975    1976  ...
#   A,CLV05_MEUR,B1G,AL                 :       :     ...
#
# The unpivot happens in ClickHouse: the extract reads the header out of the file itself and
# ARRAY JOIN turns one line into one row per period. A script that did it in Python would be
# parsing tens of billions of cells one at a time.
#
# Cells with neither a value nor a flag are dropped. Most cells of most datasets are ':' with
# nothing else, and storing them would multiply the table by an order of magnitude to record that
# a number does not exist. ':' *with* a flag survives, because 'c' for confidential says
# something.
#
# ## What drives the downloads
#
# `files/inventory?type=data` lists every dataset with its download URL and the time its data
# last changed - one request, four megabytes. That timestamp is the cache key: a dataset whose
# `last_data_change` matches what the ledger recorded is read from $STATE_DIR/files and not
# fetched. A first run downloads all 8,150; a daily run downloads the few dozen Eurostat touched,
# which is the whole reason this is a daily job rather than a weekly one.
#
# EUROSTAT_JOBS is deliberately small. These files are generated per request by a public service
# of the European Commission and nothing here is urgent.

EUROSTAT_API="${EUROSTAT_API:-https://ec.europa.eu/eurostat/api/dissemination}"
EUROSTAT_UA="${EUROSTAT_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
EUROSTAT_JOBS="${EUROSTAT_JOBS:-4}"      # concurrent downloads; do not raise
EUROSTAT_BATCH="${EUROSTAT_BATCH:-200}"  # datasets per insert
EUROSTAT_ONLY="${EUROSTAT_ONLY:-}"       # restrict to these codes, for development
EUROSTAT_CACHE=""

eurostat_init() { EUROSTAT_CACHE="$STATE_DIR/files"; mkdir -p "$EUROSTAT_CACHE"; }

es_curl() { curl -fsSL --max-time 1800 --retry 5 --retry-delay 15 --retry-all-errors \
                 -A "$EUROSTAT_UA" "$@"; }

# es_inventory -> "<code>\t<last data change>\t<last structural change>" per dataset
es_inventory() {
    es_curl "$EUROSTAT_API/files/inventory?type=data" \
      | awk -F'\t' 'NR > 1 && $2 == "DATASET" && $1 != "" { print $1 "\t" $4 "\t" $5 }'
}

# es_titles -> "<code>\t<title>" from the table of contents, which the inventory does not carry
es_titles() {
    es_curl "$EUROSTAT_API/catalogue/toc/txt" \
      | awk -F'\t' 'NR > 1 { gsub(/^"|"$/, "", $1); gsub(/^"|"$/, "", $2); gsub(/^"|"$/, "", $3);
                             gsub(/^ +| +$/, "", $1);
                             if ($3 == "dataset" && $2 != "") print toupper($2) "\t" $1 }'
}

# es_fetch <code> <stamp>   downloads unless the cached copy carries the same stamp
#
# The stamp is written beside the file rather than onto it: these are generated per request and
# carry no useful modification time of their own.
es_fetch() {
    local c="$1" stamp="$2" p="$EUROSTAT_CACHE/$1.tsv.gz"
    if [ -s "$p" ] && [ "$(cat "$p.stamp" 2>/dev/null)" = "$stamp" ]; then return 0; fi
    es_curl -o "$p.tmp" "$EUROSTAT_API/sdmx/2.1/data/$c/?format=TSV&compressed=true" || return 1
    # A dataset that has been withdrawn answers with a few hundred bytes of XML error.
    gzip -t "$p.tmp" 2>/dev/null || { rm -f "$p.tmp"; return 1; }
    mv "$p.tmp" "$p"
    printf '%s\n' "$stamp" > "$p.stamp"
}

# es_header <code> -> the first line of the dataset, from the cache
#
# `|| true` because `head` closes the pipe after one line and `zcat` dies of SIGPIPE, which with
# `set -o pipefail` is a failed command and with `set -e` is the end of the run. Decompressing a
# 200 MB file to the end to read its first line is the alternative.
es_header() { { zcat "$EUROSTAT_CACHE/$1.tsv.gz" 2>/dev/null | head -1 | tr -d '\r'; } || true; }

# es_query <extract> <code>
# The extracts read their own header, so there is nothing to substitute but the name and the
# path. That is not only tidier: an array literal of ERT_BIL_EUR_D's 13,950 period labels is
# 180 KB of query text and sed produced nothing at all for it, silently.
es_query() {
    sed -e "s|__DATASET__|$2|g" -e "s|__FILE__|$EUROSTAT_CACHE/$2.tsv.gz|g" \
        "$DATASET_DIR/extract/$1.sql"
}

# es_load_batch <extract> <table> <code...>
#
# One insert for the whole batch. An insert against this disk costs about a second whatever it
# holds, and a part is a set of objects to create now and merge later, so 8,150 inserts would be
# more waiting than work. Native blocks concatenate, so the shell loop writes one stream.
es_load_batch() {
    local what="$1" table="$2"; shift 2
    local c
    local CH_INSERT_ARGS=(--min_insert_block_size_rows 20000000
                          --min_insert_block_size_bytes 2000000000)
    {
        for c in "$@"; do
            clickhouse local --max_threads 8 --max_memory_usage 20000000000 \
                --query "$(es_query "$what" "$c") FORMAT Native" \
                || die "$c: the $what extract failed"
        done
    } | ch "${CH_INSERT_ARGS[@]}" --query "INSERT INTO \`$DB\`.\`$table\` FORMAT Native"
}

# es_load_codes <codes staging>
#
# The code lists are shared across datasets - `geo` means the same thing everywhere - so they are
# fetched once, from the SDMX codelist endpoint in its TSV form.
es_load_codes() {
    local staging="$1" d tmp
    tmp="$WORK_DIR/codelist.tsv"
    for d in $(es_curl "$EUROSTAT_API/files/inventory?type=codelist" \
               | awk -F'\t' 'NR > 1 && $1 != "" { print $1 }' | sort -u); do
        es_curl -o "$tmp" "$EUROSTAT_API/sdmx/2.1/codelist/ESTAT/$d?format=TSV" || continue
        [ -s "$tmp" ] || continue
        ch_insert_local "$staging" \
            "$(sed -e "s|__DIMENSION__|$d|g" -e "s|__FILE__|$tmp|g" "$DATASET_DIR/extract/codes.sql")" \
            || warn "$d: the code list did not load"
        rm -f "$tmp"
    done
}

eurostat_run() {
    local code stamp struct obs ser cod batch=() n=0 total=0 skipped=0
    eurostat_init
    create_tables

    obs=eurostat_observations_staging
    ser=eurostat_series_staging
    cod=eurostat_codes_staging
    # Kept across runs so a run that dies resumes at the dataset it reached.
    ch_query "CREATE TABLE IF NOT EXISTS \`$DB\`.\`$obs\` AS \`$DB\`.eurostat_observations"
    ch_query "CREATE TABLE IF NOT EXISTS \`$DB\`.\`$ser\` AS \`$DB\`.eurostat_series"
    ch_query "CREATE TABLE IF NOT EXISTS \`$DB\`.\`$cod\` AS \`$DB\`.eurostat_codes"

    log "fetching the inventory and the table of contents"
    es_inventory > "$WORK_DIR/inventory.full.tsv"
    if [ -n "$EUROSTAT_ONLY" ]; then
        awk -F'\t' -v only=" $EUROSTAT_ONLY " 'index(only, " " $1 " ")' \
            "$WORK_DIR/inventory.full.tsv" > "$WORK_DIR/inventory.tsv"
    else
        mv "$WORK_DIR/inventory.full.tsv" "$WORK_DIR/inventory.tsv"
    fi
    es_titles > "$WORK_DIR/titles.tsv" || true
    total="$(wc -l < "$WORK_DIR/inventory.tsv")"
    [ "$total" -gt 1000 ] || [ -n "$EUROSTAT_ONLY" ] \
        || die "the inventory came back with only $total datasets"
    log "$total datasets"

    if [ "$(ch_query "SELECT count() FROM \`$DB\`.\`$cod\`")" = 0 ]; then
        log "loading the code lists"
        es_load_codes "$cod"
        log "code lists: $(printf "%'d" "$(ch_query "SELECT count() FROM \`$DB\`.\`$cod\`")") codes"
    fi

    # Download first, in parallel and politely, then parse. Separating them keeps the parse from
    # waiting on the network and the network from waiting on the parse.
    log "downloading"
    rm -f "$WORK_DIR/failed.txt"
    export EUROSTAT_API EUROSTAT_UA EUROSTAT_CACHE
    export -f es_curl es_fetch
    awk -F'\t' '{ print $1 "\t" $2 }' "$WORK_DIR/inventory.tsv" \
      | xargs -P "$EUROSTAT_JOBS" -n 2 bash -c 'es_fetch "$0" "$1" || echo "$0" >> '"$WORK_DIR/failed.txt" \
      || true
    [ ! -s "$WORK_DIR/failed.txt" ] || warn "$(wc -l < "$WORK_DIR/failed.txt") dataset(s) could not be downloaded"

    log "parsing"
    while IFS=$'\t' read -r code stamp struct; do
        [ -s "$EUROSTAT_CACHE/$code.tsv.gz" ] || { skipped=$((skipped + 1)); continue; }
        if [ -f "$STATE_DIR/done/$code" ] && [ "$(cat "$STATE_DIR/done/$code")" = "$stamp" ]; then continue; fi
        batch+=("$code")
        if [ "${#batch[@]}" -ge "$EUROSTAT_BATCH" ]; then
            es_flush_batch "$obs" "$ser" "${batch[@]}"
            n=$((n + ${#batch[@]})); batch=()
            log "$n of $total parsed"
        fi
    done < "$WORK_DIR/inventory.tsv"
    [ "${#batch[@]}" -eq 0 ] || { es_flush_batch "$obs" "$ser" "${batch[@]}"; n=$((n + ${#batch[@]})); }
    [ "$skipped" = 0 ] || warn "$skipped dataset(s) had no file to parse"

    log "swapping eurostat_codes"
    replace_from_staging eurostat_codes "$cod"
    log "swapping eurostat_series"
    REPLACE_MODE=move replace_from_staging eurostat_series "$ser"
    log "swapping eurostat_observations"
    REPLACE_MODE=move replace_from_staging eurostat_observations "$obs"
    rm -rf "$STATE_DIR/done"

    log "rebuilding eurostat_datasets"
    es_build_datasets
    log "done: $(table_rows eurostat_observations) observations, $(table_rows eurostat_series) series"
}

# es_flush_batch <obs staging> <series staging> <code...>
es_flush_batch() {
    local obs="$1" ser="$2"; shift 2
    local c
    es_load_batch observations "$obs" "$@"
    es_load_batch series "$ser" "$@"
    mkdir -p "$STATE_DIR/done"
    for c in "$@"; do
        awk -F'\t' -v c="$c" '$1 == c { print $2 }' "$WORK_DIR/inventory.tsv" > "$STATE_DIR/done/$c"
    done
}

# es_build_datasets - measured from the tables, with the titles, timestamps and dimension order
# from the source.
#
# The dimension order is read from each cached file's own header rather than recovered from the
# series map, because a Map in ClickHouse does not promise to keep the order it was built in and
# the order is what makes `series` splittable by hand.
es_build_datasets() {
    local meta="$WORK_DIR/datasets.tsv" code stamp struct dims bytes
    : > "$meta"
    while IFS=$'\t' read -r code stamp struct; do
        [ -s "$EUROSTAT_CACHE/$code.tsv.gz" ] || continue
        dims="$(es_header "$code" | cut -f1 | sed 's/\\TIME_PERIOD//' | tr 'A-Z' 'a-z' | tr -d ' ')"
        bytes="$(stat -c %s "$EUROSTAT_CACHE/$code.tsv.gz")"
        printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$code" \
            "$(awk -F'\t' -v c="$code" '$1 == c { print $2; exit }' "$WORK_DIR/titles.tsv")" \
            "$dims" "$stamp" "$struct" "$bytes" >> "$meta"
    done < "$WORK_DIR/inventory.tsv"

    ch_query "DROP TABLE IF EXISTS \`$DB\`.eurostat_meta SYNC"
    ch_query "CREATE TABLE \`$DB\`.eurostat_meta
              (code String, title String, dims String, changed String, structural String, bytes UInt64)
              ENGINE = MergeTree ORDER BY code SETTINGS disk = '$(dataset_disk)'"
    ch_insert_file eurostat_meta "$meta" TSV
    full_load eurostat_datasets "
        SELECT m.code AS code, m.title AS title,
               splitByChar(',', m.dims) AS dimensions,
               parseDateTimeBestEffortOrZero(m.changed) AS last_data_change,
               parseDateTimeBestEffortOrZero(m.structural) AS last_structural_change,
               toUInt32(s.series) AS series, o.observations AS observations,
               o.first AS first, o.last AS last, m.bytes AS bytes, now() AS loaded_at
        FROM \`$DB\`.eurostat_meta AS m
        LEFT JOIN (SELECT dataset, count() AS observations, min(date) AS first, max(date) AS last
                   FROM \`$DB\`.eurostat_observations GROUP BY dataset) AS o ON o.dataset = m.code
        LEFT JOIN (SELECT dataset, count() AS series FROM \`$DB\`.eurostat_series
                   GROUP BY dataset) AS s ON s.dataset = m.code"
    ch_query "DROP TABLE \`$DB\`.eurostat_meta SYNC"
}
