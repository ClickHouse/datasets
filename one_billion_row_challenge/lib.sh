# The One Billion Row Challenge dataset. https://github.com/gunnarmorling/1brc
#
# THERE IS NO FILE TO DOWNLOAD. 1BRC ships a generator, not a dataset: everyone who takes part runs
# CreateMeasurements.java and gets their own billion rows. So this dataset is generated too - by
# ClickHouse, server-side, from the same 413 stations and the same distribution - and the generator
# is reproduced here faithfully rather than approximated.
#
# The original, from CreateMeasurements.java:
#
#     double measurement() {
#         double m = ThreadLocalRandom.current().nextGaussian(meanTemperature, 10);
#         return Math.round(m * 10.0) / 10.0;
#     }
#     ...
#     WeatherStation station = stations.get(ThreadLocalRandom.current().nextInt(stations.size()));
#
# Three details in that, and all three are reproduced below:
#
#   * the station is drawn uniformly from the 413, not weighted by anything;
#   * the temperature is Gaussian around that station's own mean with a standard deviation of 10;
#   * Math.round is round-half-UP, not round-half-even.
#
# The third one matters more than it looks. ClickHouse's round() is banker's rounding, so round(2.5)
# is 2 and Java's Math.round(2.5) is 3. floor(x * 10 + 0.5) is round-half-up for every value
# including negatives - Math.round(-2.5) is -2 and floor(-2.5 + 0.5) is -2 - so that is what is
# used. The difference shows up on a vanishing fraction of draws and would never be noticed; it is
# a line of arithmetic either way, and the faithful line is free.
#
# randNormal takes a per-row mean nowhere: "Parameter number 0 of function randNormal must be
# constant". N(mu, sigma) is mu + N(0, sigma), so the station's mean is added to a standard draw,
# which is identical and does take a column. Its second argument is the standard deviation despite
# the documentation calling it a variance - measured, randNormal(18, 10) has sigma 9.993.

ONEBRC_ROWS="${ONEBRC_ROWS:-1000000000}"
ONEBRC_TABLE="${ONEBRC_TABLE:-one_billion_row_challenge}"
# Rows per INSERT. Big enough that the per-statement overhead disappears, small enough that an
# interrupted run loses minutes rather than hours - and the loop below tops up to the target, so a
# half-written chunk costs nothing but its own rows.
ONEBRC_CHUNK="${ONEBRC_CHUNK:-50000000}"
ONEBRC_THREADS="${ONEBRC_THREADS:-8}"

# brc_load_stations <table> <tsv>
# The 413 stations, from the file in this directory. They are checked in rather than scraped at load
# time: the list is the definition of the dataset, a scrape would make the data depend on GitHub
# being up, and a silent change upstream would silently change what this table means.
brc_load_stations() {
    local table="$1" tsv="$2" n
    n="$(ch_query "SELECT count() FROM \`$DB\`.\`$table\`")"
    if [ "${n:-0}" = 413 ]; then return 0; fi
    [ "${n:-0}" = 0 ] || { log "stations table has $n rows, not 413; reloading"; ch_query "TRUNCATE TABLE \`$DB\`.\`$table\`" >/dev/null; }
    ch_insert_file "$table" "$tsv" TSV
    n="$(ch_query "SELECT count() FROM \`$DB\`.\`$table\`")"
    [ "$n" = 413 ] || die "loaded $n stations, expected 413"
    log "loaded $n stations"
}

# brc_generate <data table> <stations table> <target rows> <chunk>
#
# Tops up to exactly <target rows>, a chunk at a time. There is no ledger here and that is
# deliberate: every other loader in this collection reconciles against a file it fetched, because
# the failure that matters there is an insert that wrote nothing from a file that had something.
# Nothing was fetched here, the rows are interchangeable draws from a distribution, and the only
# thing that can be wrong is how many there are - which count() answers exactly. A run that dies
# halfway leaves a short table, and the next run adds the difference.
brc_generate() {
    local table="$1" stations="$2" target="$3" chunk="$4" have want
    have="$(ch_query "SELECT count() FROM \`$DB\`.\`$table\`")"
    if [ "${have:-0}" -gt "$target" ]; then
        die "$table already holds $have rows, more than the $target target; TRUNCATE it to start over"
    fi
    [ "${have:-0}" -lt "$target" ] || { log "$table already holds $(printf "%'d" "$have") rows"; return 0; }
    log "generating $(printf "%'d" $((target - have))) more row(s) into $table, $(printf "%'d" "$chunk") at a time"

    while [ "${have:-0}" -lt "$target" ]; do
        want=$(( target - have ))
        [ "$want" -le "$chunk" ] || want="$chunk"
        ch_query "INSERT INTO \`$DB\`.\`$table\` $(brc_select "$stations" "$want")" \
            --max_threads "$ONEBRC_THREADS" --max_insert_threads "$ONEBRC_THREADS" \
            --min_insert_block_size_rows 10000000 --min_insert_block_size_bytes 1000000000 \
            --max_memory_usage 20000000000 \
            || die "the generator insert failed with $(printf "%'d" "$have") of $(printf "%'d" "$target") rows in place"
        have="$(ch_query "SELECT count() FROM \`$DB\`.\`$table\`")"
        log "$(printf "%'d" "$have") / $(printf "%'d" "$target")"
    done
    [ "$have" = "$target" ] || die "$table holds $have rows, expected exactly $target"
}

# brc_select <stations table> <rows>
brc_select() {
    cat <<SQL
WITH (SELECT groupArray(station) FROM \`$DB\`.\`$1\`) AS names,
     (SELECT groupArray(toFloat64(mean_temperature)) FROM \`$DB\`.\`$1\`) AS means
SELECT
    names[i] AS station,
    -- mu + N(0, 10), because randNormal will not take a per-row mean; and floor(x + 0.5) rather
    -- than round(x), because Java's Math.round is half-up and ClickHouse's round() is half-even.
    toDecimal32(floor((means[i] + randNormal(0, 10)) * 10 + 0.5) / 10, 1) AS temperature
FROM (SELECT (rand() % 413) + 1 AS i FROM numbers_mt($2))
SQL
}
