# Spot instance prices across AWS, Azure and GCP: a live collector and a decade of archive.
#
# The live half asks the AWS API for price-change events every five minutes and appends them.
# The archive half is a one-off import of ~/spot-history, 38 GB in five different shapes, which
# between them reach back to April 2014. They all land in one table; `observation` and `source`
# say which is which, and spot_prices_sources records what was imported.
#
# The five shapes, all of which really are different:
#
#   1. spot.<region>.<date>T00:00:00Z.json     2024-03..06   SpotPriceHistory array, the current
#                                                            API's JSON. Price-change events.
#   2. aws-ec2-spot-price-history-<year>.tar   2017..2022    members data.<region>.<iso>.xz, each
#                                                            a TSV of SPOTINSTANCEPRICE records
#                                                            from the ORIGINAL CLI. Events.
#   3. aws-ec2-spot-price-history-2014--2015   2014-04..     a tar.xz whose members are named
#      .tpxz                                   2015-08       data-<epoch> with NO region in the
#                                                            name - region comes from the zone.
#   4. {aws}-<YYYY-MM>.zip                     2023-01..     SpotLake. DD/HH-MM-SS.csv.gz every
#                                              2024-05       ten minutes. SNAPSHOTS, with
#                                                            on-demand price and availability.
#   5. {azure,gcp}-<YYYY-MM>.zip               same          SpotLake again, hourly, and with
#                                                            different columns per cloud.
#
# The two AWS halves do not share a zone vocabulary. The API returns zone NAMES ('us-east-1a'),
# SpotLake records zone IDS ('use1-az1'), and a name is only an account-local alias for an id.
# Both are kept verbatim in `zone` because converting either way needs an account's own mapping,
# which is not in the data. Do not join the halves on it.
#
# The archive is read from disk and is not re-fetchable. It was assembled by hand from several
# publications; SPOT_ARCHIVE points at it. Nothing here downloads it, so a missing archive makes
# the import a no-op rather than an error.

SPOT_ARCHIVE="${SPOT_ARCHIVE:-$HOME/spot-history}"

# spot_fetch <start ISO> <end ISO>: the live collector - price-change events from every region.
spot_fetch() {
    local start="$1" end="$2"
    [ -s regions.tsv ] || aws ec2 describe-regions --all-regions --query 'Regions[].RegionName' --output text | tr '\t' '\n' > regions.tsv
    rm -f spot.*.json
    xargs -P 20 -I{} sh -c "aws ec2 describe-spot-price-history --region {} --start-time '$start' --end-time '$end' --output json > 'spot.{}.json' 2>/dev/null || rm -f 'spot.{}.json'" < regions.tsv
    ls spot.*.json >/dev/null 2>&1 || { warn "no data fetched for $start .. $end"; return 0; }
    ch_insert_local spot_prices "$(spot_json_select "spot.*.json")"
    rm -f spot.*.json
}

# spot_json_select <glob> - the current API's JSON, as price-change events.
#
# The region comes from the FILENAME, not the zone, because a local zone like us-west-2-lax-1a
# does not reduce to its region by chopping a letter off.
spot_json_select() {
    cat <<SQL
SELECT
    'aws' AS cloud,
    extract(_file, '^spot\\.([^.]+)\\.') AS region,
    t.AvailabilityZone AS zone,
    t.InstanceType AS instance_type,
    '' AS instance_tier,
    t.ProductDescription AS product,
    toDecimal64(t.SpotPrice, 6) AS price,
    toDecimal64(0, 6) AS on_demand_price,
    toFloat32(0) AS savings_pct,
    toFloat32(-1) AS interruption_frequency,
    toUInt8(0) AS placement_score,
    parseDateTimeBestEffort(t.Timestamp) AS time,
    toDate(time) AS date,
    'event' AS observation,
    'aws-api' AS source
FROM (
    SELECT _file, arrayJoin(SpotPriceHistory) AS t
    FROM file('$1', JSONEachRow,
        'SpotPriceHistory Array(Tuple(AvailabilityZone String, InstanceType String, ProductDescription String, SpotPrice String, Timestamp String))')
)
WHERE zone != ''
SQL
}

# spot_tsv_select <glob> <region expression> - the original CLI's SPOTINSTANCEPRICE records.
#
# Six tab-separated fields with no header: the literal 'SPOTINSTANCEPRICE', price, timestamp,
# instance type, product, zone. The timestamp carries an offset like -0800 without a colon,
# which parseDateTimeBestEffort handles and toDateTime does not.
spot_tsv_select() {
    cat <<SQL
SELECT
    'aws' AS cloud,
    $2 AS region,
    c6 AS zone,
    c4 AS instance_type,
    '' AS instance_tier,
    c5 AS product,
    toDecimal64OrZero(c2, 6) AS price,
    toDecimal64(0, 6) AS on_demand_price,
    toFloat32(0) AS savings_pct,
    toFloat32(-1) AS interruption_frequency,
    toUInt8(0) AS placement_score,
    parseDateTimeBestEffortOrZero(c3) AS time,
    toDate(time) AS date,
    'event' AS observation,
    'aws-api' AS source
FROM file('$1', TSV, 'c1 String, c2 String, c3 String, c4 String, c5 String, c6 String')
WHERE c1 = 'SPOTINSTANCEPRICE' AND c6 != '' AND time > toDateTime(0)
SQL
}

# spot_spotlake_select <glob> <cloud> - SpotLake's snapshots. One shape per cloud.
#
# The timestamp comes from the path, not from a column, because the column is not always there.
# SpotLake changed its CSV header three times for AWS and FIVE times for Azure between January
# and July 2023: the earliest files carry no time at all, then a lowercase `time` and an `id`
# appear, and finally a capitalised `Time` moves to the front and the columns are reordered.
# Some months change mid-month - 2023-03, 2023-04 and 2023-06 all do, and June 2023 alone holds
# four different Azure headers, one of which drops Region entirely. The path,
# <cloud>-YYYY-MM/DD/HH-MM-SS.csv.gz, is the one thing every generation shares, and wherever a
# `time` or `Time` column does exist it agrees with the path exactly, so nothing is lost.
#
# That drift is invisible to ClickHouse, which is the part worth spelling out. A column named in
# the structure but absent from a CSVWithNames header is NOT an error: it is silently filled with
# the type's default. Reading the early files with `Time String` in the structure gave an empty
# string, a zero timestamp, and rows quietly discarded by the WHERE - a third of a month loaded
# and reported as a success. Hence the file-count check in spot_import. Two related behaviours,
# both relied on here: header matching is CASE-INSENSITIVE, which is the only reason the
# lowercase-`time` generation ever worked, and columns in the file but not in the structure
# (`id`) are skipped rather than rejected.
#
# Azure's `IF` is genuinely absent before February 2023, and comes out empty for those months -
# which is what the -1 "not reported" sentinel below is for. Do not read it as zero risk.
spot_spotlake_time="parseDateTimeBestEffortOrZero(concat(g[1], '-', g[2], ' ', g[3], ':', g[4], ':', g[5]))"
spot_spotlake_with="WITH extractGroups(_path, '([0-9]{4}-[0-9]{2})/([0-9]{2})/([0-9]{2})-([0-9]{2})-([0-9]{2})[.]csv[.]gz\$') AS g"

spot_spotlake_select() {
    local glob="$1"
    local cloud="$2"
    case "$cloud" in
    aws) cat <<SQL
$spot_spotlake_with
SELECT
    'aws' AS cloud, Region AS region, AZ AS zone, InstanceType AS instance_type,
    '' AS instance_tier, '' AS product,
    toDecimal64OrZero(SpotPrice, 6) AS price,
    toDecimal64OrZero(OndemandPrice, 6) AS on_demand_price,
    toFloat32OrZero(Savings) AS savings_pct,
    toFloat32OrZero(IF) AS interruption_frequency,
    toUInt8OrZero(SPS) AS placement_score,
    $spot_spotlake_time AS time,
    toDate(time) AS date, 'snapshot' AS observation, 'spotlake' AS source
FROM file('$glob', CSVWithNames,
    'InstanceType String, AZ String, SpotPrice String, Region String, SPS String, OndemandPrice String, IF String, Savings String')
WHERE Region != '' AND time > toDateTime(0)
SQL
    ;;
    azure) cat <<SQL
$spot_spotlake_with
SELECT
    'azure' AS cloud, Region AS region, '' AS zone, InstanceType AS instance_type,
    InstanceTier AS instance_tier, '' AS product,
    toDecimal64OrZero(SpotPrice, 6) AS price,
    toDecimal64OrZero(OndemandPrice, 6) AS on_demand_price,
    toFloat32OrZero(Savings) AS savings_pct,
    if(IF = '', toFloat32(-1), toFloat32OrZero(IF)) AS interruption_frequency,
    toUInt8(0) AS placement_score,
    $spot_spotlake_time AS time,
    toDate(time) AS date, 'snapshot' AS observation, 'spotlake' AS source
FROM file('$glob', CSVWithNames,
    'InstanceTier String, InstanceType String, Region String, OndemandPrice String, SpotPrice String, IF String, Savings String')
-- NOT a test on Region, which is what the other two clouds do and what this did first.
-- For nine days in June 2023 SpotLake's Azure collector emitted no Region column at all - 200
-- files, 5.5 million rows of perfectly good prices with no place attached - and requiring a
-- region silently threw every one of them away. They are kept, with an empty region, because
-- discarding real observations is worse than carrying a labelled hole; see spot_prices.sql.
WHERE InstanceType != '' AND time > toDateTime(0)
SQL
    ;;
    gcp) cat <<SQL
$spot_spotlake_with
SELECT
    'gcp' AS cloud, Region AS region, '' AS zone, InstanceType AS instance_type,
    '' AS instance_tier, '' AS product,
    -- GCP's header has spaces in it: 'OnDemand Price', 'Spot Price'. They have to be quoted
    -- here as well as in the structure, which the first version of this did only in the latter.
    toDecimal64OrZero(\`Spot Price\`, 6) AS price,
    toDecimal64OrZero(\`OnDemand Price\`, 6) AS on_demand_price,
    toFloat32OrZero(Savings) AS savings_pct,
    toFloat32(-1) AS interruption_frequency,
    toUInt8(0) AS placement_score,
    $spot_spotlake_time AS time,
    toDate(time) AS date, 'snapshot' AS observation, 'spotlake' AS source
FROM file('$glob', CSVWithNames,
    'InstanceType String, Region String, \`OnDemand Price\` String, \`Spot Price\` String, Savings String')
WHERE Region != '' AND time > toDateTime(0)
SQL
    ;;
    esac
}

# spot_done <unit> - has this archive unit already been imported?
spot_done() {
    [ "$(ch_query "SELECT count() FROM \`$DB\`.spot_prices_sources FINAL WHERE unit = '$1'" 2>/dev/null || echo 0)" != 0 ]
}

# spot_import <unit> <select SQL> <cloud> <source> <observation> <format> <bytes> <from date>
#               <to date> [expected distinct timestamps]
#
# Every unit goes through here so that a failure is undone by name rather than leaving half a
# month in the table, and so that the ledger is written only on success.
#
# The ledger's time span is measured, not assumed from the unit's name - an archive whose
# contents do not match its label is exactly what this is meant to reveal. The date bounds are
# passed in only to keep the measuring query on the part of the key it can prune.
#
# A non-zero row count is not enough to call an import good. The SpotLake months are one file
# per snapshot, so the number of distinct timestamps must equal the number of files; when the
# header drifted mid-month, ClickHouse defaulted the missing column instead of complaining and
# two thirds of March 2023 vanished behind a cheerful "33,213,880 rows". Callers that know how
# many files they unpacked pass that count as the last argument and the import fails if the data
# does not account for every one of them.
spot_import() {
    local unit="$1" sel="$2" cloud="$3" src="$4" obs="$5" fmt="$6" bytes="$7" lo="$8" hi="$9"
    local expect="${10:-0}"
    local qid rows span first last stamps
    qid="spot-$(echo "$unit" | tr '/' '-')-$(date -u +%s)"
    if ! INSERT_QUERY_ID="$qid" ch_insert_local spot_prices "$sel" \
            --max_memory_usage 40000000000 --max_threads 8 --max_insert_threads 8 \
            --input_format_allow_errors_ratio 0.001 --input_format_allow_errors_num 1000; then
        warn "$unit: the insert failed"
        drop_parts_of spot_prices "$qid"
        return 1
    fi
    rows="$(inserted_rows "$qid")"
    if [ "${rows:-0}" = 0 ]; then
        warn "$unit: produced no rows"
        drop_parts_of spot_prices "$qid"
        return 1
    fi
    span="$(ch_query "SELECT concat(toString(min(time)), '|', toString(max(time)), '|', toString(uniqExact(time)))
                      FROM \`$DB\`.spot_prices
                      WHERE cloud = '$cloud' AND source = '$src' AND date BETWEEN '$lo' AND '$hi'")"
    first="${span%%|*}"; stamps="${span##*|}"; last="${span#*|}"; last="${last%|*}"
    if [ "$expect" -gt 0 ] && [ "${stamps:-0}" -lt "$expect" ]; then
        warn "$unit: $stamps distinct timestamps from $expect files - some contributed nothing"
        drop_parts_of spot_prices "$qid"
        return 1
    fi
    ch_query "INSERT INTO \`$DB\`.spot_prices_sources
        (unit, cloud, source, observation, format, rows, bytes, files, first_time, last_time, loaded_at)
        VALUES ('$unit', '$cloud', '$src', '$obs', '$fmt', ${rows:-0}, ${bytes:-0}, ${expect:-0},
                toDateTime('$first'), toDateTime('$last'), now())" >/dev/null
    log "$unit: $(printf "%'d" "${rows:-0}") rows, $first .. $last"
}

# spot_import_spotlake <cloud> <YYYY-MM> - one month of SpotLake snapshots.
#
# A month is 4,464 ten-minute files for AWS and ~744 hourly ones for Azure and GCP. They are
# unpacked to a working directory and read through one glob; ClickHouse decompresses the .csv.gz
# members by extension, so there is no separate gunzip step.
spot_import_spotlake() {
    local cloud="$1" ym="$2"
    local zip="$SPOT_ARCHIVE/$cloud-$ym.zip" unit="spotlake/$cloud/$ym"
    local dir="$WORK_DIR/sl-$cloud-$ym" bytes lo hi rc
    [ -f "$zip" ] || return 0
    spot_done "$unit" && return 0
    bytes="$(stat -c%s "$zip")"
    rm -rf "$dir"; mkdir -p "$dir"
    if ! unzip -oq "$zip" -d "$dir"; then warn "$unit: could not unpack"; rm -rf "$dir"; return 1; fi
    lo="$ym-01"; hi="$(ch_query "SELECT toString(toLastDayOfMonth(toDate('$ym-01')))")"
    rc=0
    local files
    files="$(find "$dir" -name '*.csv.gz' -type f | wc -l)"
    spot_import "$unit" "$(spot_spotlake_select "$dir/**/*.csv.gz" "$cloud")" \
        "$cloud" spotlake snapshot zip-csv-gz "$bytes" "$lo" "$hi" "$files" || rc=1
    rm -rf "$dir"
    return $rc
}

# spot_import_tar <year> - one year of the original CLI's output.
#
# Members are data.<region>.<iso>.xz. The region is in the member NAME, and _file carries it
# after extraction, so the select reads it from there rather than from the zone.
spot_import_tar() {
    local y="$1"
    local tar="$SPOT_ARCHIVE/aws-ec2-spot-price-history-$y.tar" unit="aws-api/tar/$y"
    local dir="$WORK_DIR/tar-$y" bytes rc
    [ -f "$tar" ] || return 0
    spot_done "$unit" && return 0
    bytes="$(stat -c%s "$tar")"
    rm -rf "$dir"; mkdir -p "$dir"
    if ! tar xf "$tar" -C "$dir"; then warn "$unit: could not unpack"; rm -rf "$dir"; return 1; fi
    rc=0
    spot_import "$unit" "$(spot_tsv_select "$dir/*.xz" "extract(_file, '^data\\.([a-z0-9-]+)\\.')")" \
        aws aws-api event tar-xz "$bytes" "$y-01-01" "$y-12-31" || rc=1
    rm -rf "$dir"
    return $rc
}

# spot_import_tpxz - the 2014-2015 archive.
#
# Its members carry no region. They are named data-<epoch> - a collection timestamp, not a place
# - so the region has to come from the zone, by dropping the trailing letter. That is safe here
# only because local zones, whose names do not reduce that way, did not exist until 2019.
spot_import_tpxz() {
    local f="$SPOT_ARCHIVE/aws-ec2-spot-price-history-2014--2015.tpxz" unit="aws-api/tpxz/2014-2015"
    local dir="$WORK_DIR/tpxz" bytes rc
    [ -f "$f" ] || return 0
    spot_done "$unit" && return 0
    bytes="$(stat -c%s "$f")"
    rm -rf "$dir"; mkdir -p "$dir"
    if ! xzcat "$f" | tar xf - -C "$dir"; then warn "$unit: could not unpack"; rm -rf "$dir"; return 1; fi
    # Empty members exist - the first one is zero bytes - and an empty glob match is not an error.
    find "$dir" -type f -size 0 -delete
    rc=0
    spot_import "$unit" "$(spot_tsv_select "$dir/**/data-*" "extract(zone, '^(.*[0-9])[a-z]\$')")" \
        aws aws-api event tpxz "$bytes" 2014-01-01 2015-12-31 || rc=1
    rm -rf "$dir"
    return $rc
}

# spot_import_json <YYYY-MM> - a month of loose API JSON.
spot_import_json() {
    local ym="$1" n bytes hi rc
    local unit="aws-api/json/$ym"
    n="$(ls "$SPOT_ARCHIVE"/spot.*."$ym"-*.json 2>/dev/null | wc -l)"
    [ "$n" -gt 0 ] || return 0
    spot_done "$unit" && return 0
    bytes="$(du -cb "$SPOT_ARCHIVE"/spot.*."$ym"-*.json 2>/dev/null | tail -1 | cut -f1)"
    hi="$(ch_query "SELECT toString(toLastDayOfMonth(toDate('$ym-01')))")"
    rc=0
    spot_import "$unit" "$(spot_json_select "$SPOT_ARCHIVE/spot.*.$ym-*.json")" \
        aws aws-api event json "$bytes" "$ym-01" "$hi" || rc=1
    return $rc
}

# spot_archive_units - everything the archive offers, in a sensible order.
spot_archive_units() {
    [ -d "$SPOT_ARCHIVE" ] || return 0
    ls "$SPOT_ARCHIVE" 2>/dev/null | sed -nE '
        s/^aws-ec2-spot-price-history-2014--2015\.tpxz$/tpxz/p
        s/^aws-ec2-spot-price-history-([0-9]{4})\.tar$/tar \1/p
        s/^(aws|azure|gcp)-([0-9]{4}-[0-9]{2})\.zip$/spotlake \1 \2/p' | sort -u
    ls "$SPOT_ARCHIVE"/spot.*.json 2>/dev/null \
        | sed -nE 's#.*/spot\.[a-z0-9-]+\.([0-9]{4}-[0-9]{2})-.*#json \1#p' | sort -u
}

################################################################################
# Placement scores - the other half of the question, from the FGCS artifact
################################################################################
#
# What this is and why it is not in spot_prices. SpotLake's reproducibility artifact for its
# Future Generation Computer Systems paper (doi 10.5281/zenodo.20351146, CC BY 4.0) contains no
# price history the monthly archive does not already have - the aggregates in it are averages of
# the same 2023-2024 data. What it does contain, and nothing else published does, is PLACEMENT
# SCORES asked at up to eleven different capacities, for June 2025 and March 2026 - a year and a
# half past the May 2024 end of the price archive - plus six days of a January 2024 AWS probe
# that the authors call the sole surviving copy. A score has no price in it, so it gets its own
# table rather than a column of nulls in the other one.
#
# They are sample months. The artifact backs a paper, not an archive service, so it holds the
# months the paper needed and nothing between them.
#
# Three streams, three shapes, as usual:
#
#   premerge-2025-06/<cloud>/YYYY-MM/DD/HH-MM_sps_<N>.pkl.gz   AWS 2025-06 and 2026-03, Azure
#                                                              2026-03; gzipped pandas
#                                                              DataFrames, one file per capacity
#                                                              per 10 minutes
#   premerge-2025-06/azure/2025-06-{n1,multi}/DD/HH-MM-SS       Azure June 2025, as CSV instead,
#     .csv.gz                                                   split into a one-node and a
#                                                              multi-node stream
#   azure-specific-2025-06/2025/06/zf/DD/HH-MM-SS.csv.gz       Azure June 2025 again, all eleven
#                                                              capacities inside one cycle
#   aws-targetcapacity-2024-01/DD/HH-MM-SS.csv                 AWS, 10-15 January 2024, plain
#                                                              CSV, the authors' sole copy
SPOT_SPS_URL="${SPOT_SPS_URL:-https://zenodo.org/records/20351146/files/spotlake-fgcs-artifact.zip}"
SPOT_SPS_ROOT=""

# spot_sps_unpack - make sure the artifact is on disk and unpacked, once.
#
# 5.4 GB over the wire and 6 GB unpacked, so both steps are skipped if they already happened;
# SPOT_SPS_ZIP points at a copy that is already local.
spot_sps_unpack() {
    local dir="$WORK_DIR/sps" zip="${SPOT_SPS_ZIP:-$WORK_DIR/spotlake-fgcs-artifact.zip}"
    SPOT_SPS_ROOT="$dir/spotlake-fgcs-artifact/data"
    [ -d "$SPOT_SPS_ROOT/reference-streams" ] && return 0
    if [ ! -s "$zip" ]; then
        log "fetching the FGCS artifact (5.4 GB)"
        # -P rather than -O: wget cannot resume into a -O target, see lib/common.sh fetch().
        wget -q -c -P "$WORK_DIR" "$SPOT_SPS_URL" || { warn "could not fetch the artifact"; return 1; }
        zip="$WORK_DIR/spotlake-fgcs-artifact.zip"
    fi
    log "unpacking the FGCS artifact"
    mkdir -p "$dir"
    unzip -oq "$zip" 'spotlake-fgcs-artifact/data/reference-streams/*' \
                     'spotlake-fgcs-artifact/data/aws-targetcapacity-2024-01/*' -d "$dir" \
        || { warn "could not unpack the artifact"; return 1; }
    return 0
}

# spot_sps_import <unit> <producer shell command> <cloud> <source> <distinct expr> <expected>
#                 <from date> <to date>
#
# The same contract as spot_import next door - undo by query id on failure, ledger only on
# success, and a count that must account for every file - but the rows arrive as TSV on a pipe
# rather than from a SELECT, because pandas pickles are not something ClickHouse can read.
#
# <distinct expr> is what one file contributes exactly one of: a timestamp for the streams that
# put every capacity in one file, a (time, capacity) pair for the ones that split them.
spot_sps_import() {
    local unit="$1" producer="$2" cloud="$3" src="$4" distinct="$5" expect="$6" lo="$7" hi="$8"
    local qid rows n
    spot_done "$unit" && return 0
    qid="sps-$(echo "$unit" | tr '/' '-')-$(date -u +%s)"
    if ! eval "$producer" | ch ${CH_INSERT_ARGS[@]+"${CH_INSERT_ARGS[@]}"} --query_id "$qid" \
            --max_insert_threads 8 \
            --query "INSERT INTO \`$DB\`.spot_placement_scores
                     (cloud, region, zone, instance_type, instance_tier, target_capacity, score, time, source)
                     FORMAT TSV"; then
        warn "$unit: the insert failed"
        drop_parts_of spot_placement_scores "$qid"
        return 1
    fi
    rows="$(inserted_rows "$qid")"
    if [ "${rows:-0}" = 0 ]; then
        warn "$unit: produced no rows"
        drop_parts_of spot_placement_scores "$qid"
        return 1
    fi
    # --use_query_condition_cache 0 is not tuning, it is avoiding a server crash. This exact
    # query aborted ClickHouse 26.11 inside filterPartsByQueryConditionCache on 2026-10-24,
    # taking every other query on the writer down with it, and the same signature had already
    # appeared on 2026-10-21 against a different table. The trigger here was recreating
    # spot_placement_scores under its own fixed UUID with a changed ORDER BY: the cache keys on
    # the UUID, so entries recorded against the old sort key were replayed against the new one.
    # SYSTEM DROP QUERY CONDITION CACHE after any such recreate, and do not let a loader's own
    # bookkeeping query be the thing that kills the server.
    n="$(ch_query "SELECT uniqExact($distinct) FROM \`$DB\`.spot_placement_scores
                   WHERE cloud = '$cloud' AND source = '$src' AND date BETWEEN '$lo' AND '$hi'" \
                  --use_query_condition_cache 0)"
    if [ "${n:-0}" -lt "$expect" ]; then
        warn "$unit: $n of $expect files accounted for - some contributed nothing"
        drop_parts_of spot_placement_scores "$qid"
        return 1
    fi
    ch_query "INSERT INTO \`$DB\`.spot_prices_sources
        (unit, cloud, source, observation, format, rows, bytes, files, first_time, last_time, loaded_at)
        SELECT '$unit', '$cloud', '$src', 'score', 'pkl-gz', ${rows:-0}, 0, $expect,
               min(time), max(time), now()
        FROM \`$DB\`.spot_placement_scores
        WHERE cloud = '$cloud' AND source = '$src' AND date BETWEEN '$lo' AND '$hi'" >/dev/null
    log "$unit: $(printf "%'d" "${rows:-0}") rows from $expect files"
}

# spot_import_sps_premerge <cloud> <YYYY-MM> - a month of the reference stream.
spot_import_sps_premerge() {
    local cloud="$1" ym="$2"
    local dir="$SPOT_SPS_ROOT/reference-streams/premerge-2025-06/$cloud/$ym"
    local unit="sps/premerge/$cloud/$ym" files hi
    [ -d "$dir" ] || return 0
    spot_done "$unit" && return 0
    files="$(find "$dir" -name '*.pkl.gz' -type f | wc -l)"
    [ "$files" -gt 0 ] || return 0
    hi="$(ch_query "SELECT toString(toLastDayOfMonth(toDate('$ym-01')))")"
    spot_sps_import "$unit" \
        "find '$dir' -name '*.pkl.gz' -type f | '$DATASET_DIR/sps_to_tsv.py' '$cloud' spotlake-premerge 8" \
        "$cloud" spotlake-premerge "(time, target_capacity)" "$files" "$ym-01" "$hi"
}

# spot_csv_files_with_rows <dir> - how many .csv.gz under <dir> hold at least one data row.
#
# The completeness guard counts files that CAN contribute, not files that exist, because the
# archive contains header-only ones: a collection cycle that returned nothing still wrote a file.
# June 2025 has exactly one, zf/11/16-50-00.csv.gz, 31 bytes and a single line, and counting it
# as missing would fail an otherwise perfect month forever. Reading two lines of each file is a
# few seconds for a month and is the only way to tell "empty at the source" from "lost by us".
spot_csv_files_with_rows() {
    find "$1" -name '*.csv.gz' -type f -print0 \
        | xargs -0 -r -P 8 -I{} sh -c 'test "$(zcat "{}" 2>/dev/null | head -2 | wc -l)" -gt 1 && echo x' \
        | wc -l
}

# spot_import_sps_azure_csv <unit suffix> <directory> <YYYY-MM> <source> - Azure's CSV streams.
#
# Three directories, one shape. The artifact holds the same Azure CSV three times over:
# `azure-specific-2025-06` (every capacity inside one ten-minute cycle), and the premerge
# `2025-06-n1` and `2025-06-multi` pair (one node, and many, asked as separate streams). They
# differ only in which capacities they carry, so they share a loader.
#
# These are the only files that spell the score in words, and the reason `score` is an Int8
# rather than an enum: High/Medium/Low are 3/2/1, and RestrictedSkuNotAvailable is the -1 that
# means "we will not say", not "unlikely".
#
# The timestamp comes from the last two path components - <DD>/<HH-MM-SS>.csv.gz - with the month
# supplied by the caller, because the two layouts disagree about everything above that
# (`2025/06/zf/DD` against `2025-06-n1/DD`) and agree about that.
spot_import_sps_azure_csv() {
    local suffix="$1" dir="$2" ym="$3" src="$4"
    local unit="sps/azure-csv/$suffix" files hi sel
    [ -d "$dir" ] || return 0
    spot_done "$unit" && return 0
    files="$(spot_csv_files_with_rows "$dir")"
    [ "$files" -gt 0 ] || return 0
    hi="$(ch_query "SELECT toString(toLastDayOfMonth(toDate('$ym-01')))")"
    sel="$WORK_DIR/sps-azure-csv-$suffix.sql"
    cat > "$sel" <<SQL
WITH extractGroups(_path, '/([0-9]{2})/([0-9]{2})-([0-9]{2})-([0-9]{2})[.]csv[.]gz\$') AS g
SELECT 'azure', Region, AvailabilityZone, InstanceType, InstanceTier,
       toUInt16OrZero(DesiredCount),
       transform(Score, ['High', 'Medium', 'Low'], [3, 2, 1], -1),
       parseDateTimeBestEffortOrZero(concat('$ym-', g[1], ' ', g[2], ':', g[3], ':', g[4])),
       '$src'
-- AvailabilityZone is in the 'zt' stream and in none of the others, and a column named in the
-- structure but missing from a CSVWithNames header is filled with the default rather than
-- rejected - so one structure reads all four streams and the zone-less ones come out ''. That
-- is the same behaviour that silently lost two thirds of March 2023, used deliberately here;
-- the file-count guard is what keeps it honest.
FROM file('$dir/**/*.csv.gz', CSVWithNames,
    'DesiredCount String, Region String, InstanceTier String, InstanceType String, Score String, AvailabilityZone String')
WHERE InstanceType != ''
FORMAT TSV
SQL
    # One file is one timestamp here - every capacity is inside it - so the exact guard is the
    # timestamp count. That only works because each substream carries its own `source`: all
    # three cover June 2025 at the same ten-minute marks, and a shared source would let one
    # stream's timestamps vouch for another's missing files.
    spot_sps_import "$unit" "clickhouse local --queries-file '$sel'" \
        azure "$src" "time" "$files" "$ym-01" "$hi"
}

# spot_import_sps_targetcapacity <YYYY-MM> - the January 2024 AWS probe, the authors' sole copy.
#
# Plain CSV with a real Time column, and the one stream whose capacities are 2, 3, 4, 20 and 30
# as well as 5 - it is the experiment that asked how the score moves with the size of the ask.
# One file per timestamp, every capacity inside it.
spot_import_sps_targetcapacity() {
    local ym="$1"
    local dir="$SPOT_SPS_ROOT/aws-targetcapacity-$ym"
    local unit="sps/targetcapacity/$ym" files hi sel
    [ -d "$dir" ] || return 0
    spot_done "$unit" && return 0
    files="$(find "$dir" -name '*.csv' -type f | wc -l)"
    [ "$files" -gt 0 ] || return 0
    hi="$(ch_query "SELECT toString(toLastDayOfMonth(toDate('$ym-01')))")"
    sel="$WORK_DIR/sps-targetcapacity-$ym.sql"
    cat > "$sel" <<SQL
WITH extractGroups(_path, 'aws-targetcapacity-([0-9]{4}-[0-9]{2})/([0-9]{2})/([0-9]{2})-([0-9]{2})-([0-9]{2})[.]csv\$') AS g
SELECT 'aws', Region, AvailabilityZoneId, InstanceType, '',
       toUInt16OrZero(TargetCapacity), toInt8OrZero(Score),
       parseDateTimeBestEffortOrZero(concat(g[1], '-', g[2], ' ', g[3], ':', g[4], ':', g[5])),
       'spotlake-targetcapacity'
FROM file('$dir/**/*.csv', CSVWithNames,
    'Region String, AvailabilityZoneId String, Score String, TargetCapacity String, InstanceType String')
WHERE Region != ''
FORMAT TSV
SQL
    spot_sps_import "$unit" "clickhouse local --queries-file '$sel'" \
        aws spotlake-targetcapacity "time" "$files" "$ym-01" "$hi"
}

# spot_sps_units - every placement-score unit the artifact offers.
spot_sps_units() {
    local d="$SPOT_SPS_ROOT/reference-streams/premerge-2025-06"
    [ -d "$d" ] || return 0
    local cloud ym
    for cloud in aws azure; do
        [ -d "$d/$cloud" ] || continue
        for ym in $(ls "$d/$cloud" 2>/dev/null | sort); do echo "premerge $cloud $ym"; done
    done
    local sub
    for sub in "$SPOT_SPS_ROOT/reference-streams/premerge-2025-06/azure"/*-n1 \
               "$SPOT_SPS_ROOT/reference-streams/premerge-2025-06/azure"/*-multi; do
        [ -d "$sub" ] && echo "azure-csv ${sub##*/}"
    done
    # azure-specific carries TWO parallel streams at the same timestamps - 'zf' asks without
    # pinning a zone and 'zt' asks per zone - so they are separate units with separate sources.
    # Loading them as one made the file-count guard compare 8,617 files against 4,309 timestamps.
    local zd="$SPOT_SPS_ROOT/reference-streams/azure-specific-2025-06/2025/06"
    if [ -d "$zd" ]; then
        for sub in $(ls "$zd" 2>/dev/null | sort); do echo "azure-specific 2025-06 $sub"; done
    fi
    local tc
    for tc in "$SPOT_SPS_ROOT"/aws-targetcapacity-*; do
        [ -d "$tc" ] && echo "targetcapacity ${tc##*aws-targetcapacity-}"
    done
    return 0
}

# ------------------------------------------------------------------------------------------------
# The Cloud mirror: filling the event feed's holes from another collector's copy.
#
# A second collector runs the same describe-spot-price-history loop into `default.spot` on a
# ClickHouse Cloud service (credentials in config.env as <SPOT_CLOUD_PREFIX>_CH_*). It is the
# collector the 2024-03..06 JSON archive came from: over that window the two agree row for row,
# 36,289,153 rows FINAL with an identical hash once its one-letter `az` is glued back onto the
# region. Its rows are therefore loaded as what they are - source 'aws-api', observation 'event' -
# and the ledger unit 'aws-api/cloud/<from>' is the only place their provenance is recorded.
#
# WHAT IS COPIED IS OUR HOLES, NOT THE MIRROR. Each run finds every silence longer than
# SPOT_CLOUD_GAP_MIN minutes in our own AWS event timeline, plus the tail after its last event,
# and copies only those windows. Never the windows our collector already covers, because a zone
# NAME is an account-local alias: the same price change seen from two accounts can arrive as
# 'us-east-1a' from one and 'us-east-1c' from the other, the whole-row ReplacingMergeTree key
# would keep both, and every count over that window would double. Filling silences cannot
# collide, since there is nothing of ours there to collide with.
#
# Fifteen minutes because the mirror's own longest silence anywhere in 2024-03..2026-01 is
# twelve: an interval quieter than that means a collector was not running, not that the market
# was calm. The window edges are exclusive - the events at our last second before a silence and
# our first after it stay ours.
#
# Interrupting it is safe. The plan is written to disk before the first insert and a resumed
# run executes THAT plan, not a fresh one: re-planning after a partial insert would see the
# half-filled window as covered and lose the rest of it silently. Re-inserting a window is
# harmless, because a row identical in every column collapses into the original on merge, and
# the verification counts FINAL so it sees the collapsed number. The ledger is written per
# window only after its count matches.
SPOT_CLOUD_PREFIX="${SPOT_CLOUD_PREFIX:-MARKETING}"
SPOT_CLOUD_TABLE="${SPOT_CLOUD_TABLE:-spot}"
SPOT_CLOUD_GAP_MIN="${SPOT_CLOUD_GAP_MIN:-15}"

# spot_cloud_configured - are the mirror's credentials present? Absent is not an error.
spot_cloud_configured() {
    local v
    for v in "${SPOT_CLOUD_PREFIX}_CH_HOST" "${SPOT_CLOUD_PREFIX}_CH_USER" "${SPOT_CLOUD_PREFIX}_CH_PASSWORD"; do
        [ -n "${!v:-}" ] || return 1
    done
}

# spot_cloud_plan <dir> - write the windows to copy to <dir>/plan as "from<TAB>to", inclusive
# seconds, split at month boundaries so each one is a size that verifies in seconds.
#
# The scan starts a day before where the previous complete run stopped (<dir>/checked), or at the
# mirror's first event on the first run. The point just before the scan is treated as covered and
# the point just after the mirror's last event too, so the head and the tail come out as ordinary
# silences. A day of overlap is enough: our own collector only ever appends at "now".
spot_cloud_plan() {
    local dir="$1" span cmin wm from
    span="$(cloud_client --query "SELECT concat(toString(min(time)), '|', toString(max(time))) FROM \`$CLOUD_DB\`.\`$SPOT_CLOUD_TABLE\`")" \
        || { warn "cloud mirror: could not read its time range"; return 1; }
    cmin="${span%|*}"; wm="${span#*|}"
    [ "$cmin" != "1970-01-01 00:00:00" ] || { warn "cloud mirror: the source table is empty"; return 1; }
    from="$cmin"
    if [ -s "$dir/checked" ]; then
        from="$(ch_query "SELECT toString(greatest(toDateTime('$cmin'), toDateTime('$(cat "$dir/checked")') - INTERVAL 1 DAY))")"
    fi
    # The hours the mirror actually has, so that a silence of ours it cannot fill either is not
    # planned at all. Without this, the mirror resuming after its January stop would plan every
    # half-hour hole our own collector left in 2026-08..11 - about a thousand of them - and pay a
    # FINAL count on the Cloud side for each, only to find nothing there.
    local hours
    hours="$(cloud_client --query "SELECT groupArray(h) FROM (SELECT DISTINCT toUInt32(toStartOfHour(time)) AS h
                                   FROM \`$CLOUD_DB\`.\`$SPOT_CLOUD_TABLE\`
                                   WHERE time >= toDateTime('$from') AND time <= toDateTime('$wm'))")" \
        || { warn "cloud mirror: could not read its coverage"; return 1; }
    [ "$hours" != "[]" ] || hours="[toUInt32(0)]"
    ch_query "
        WITH $hours AS hours, gaps AS (
            SELECT t + 1 AS lo, nt - 1 AS hi FROM (
                SELECT t, leadInFrame(t) OVER (ORDER BY t ROWS BETWEEN CURRENT ROW AND 1 FOLLOWING) AS nt
                FROM (
                    SELECT DISTINCT time AS t FROM \`$DB\`.spot_prices
                    WHERE cloud = 'aws' AND source = 'aws-api'
                      AND time >= toDateTime('$from') AND time <= toDateTime('$wm')
                    UNION ALL SELECT toDateTime('$from') - 1
                    UNION ALL SELECT toDateTime('$wm') + 1))
            WHERE nt > t + INTERVAL $SPOT_CLOUD_GAP_MIN MINUTE)
        SELECT toString(w_lo), toString(w_hi) FROM (
            SELECT greatest(lo, toDateTime(m)) AS w_lo,
                   least(hi, toDateTime(m + INTERVAL 1 MONTH) - 1) AS w_hi
            FROM gaps
            ARRAY JOIN arrayMap(i -> addMonths(toStartOfMonth(lo), i),
                                range(toUInt32(dateDiff('month', toStartOfMonth(lo), toStartOfMonth(hi)) + 1))) AS m)
        WHERE arrayExists(h -> h + 3599 >= toUInt32(w_lo) AND h <= toUInt32(w_hi), hours)
        ORDER BY w_lo
        FORMAT TSV" > "$dir/plan.tmp" || { rm -f "$dir/plan.tmp"; return 1; }
    printf '%s' "$wm" > "$dir/plan.wm"
    mv "$dir/plan.tmp" "$dir/plan"
    log "cloud mirror: scanned $from .. $wm, $(wc -l < "$dir/plan") window(s) to copy"
}

# spot_cloud_window <from> <to> - copy one window and prove it landed whole.
spot_cloud_window() {
    local lo="$1" hi="$2" cond stats want first last got unit
    cond="time >= toDateTime('$lo') AND time <= toDateTime('$hi')"
    # FINAL on the source too: it is a ReplacingMergeTree with the same whole-row key, and an
    # unmerged repeat there would otherwise be counted on its side and collapsed on ours.
    stats="$(cloud_client --query "SELECT concat(toString(count()), '|', toString(min(time)), '|', toString(max(time)))
                                   FROM \`$CLOUD_DB\`.\`$SPOT_CLOUD_TABLE\` FINAL WHERE $cond")" || return 1
    want="${stats%%|*}"; last="${stats##*|}"; first="${stats#*|}"; first="${first%|*}"
    [ -n "$want" ] || return 1
    if [ "$want" = 0 ]; then log "cloud mirror: $lo .. $hi: the mirror has nothing there either"; return 0; fi

    cloud_client --query "
        SELECT 'aws' AS cloud, region, concat(region, az) AS zone, type AS instance_type,
               '' AS instance_tier, product, price, toDecimal64(0, 6) AS on_demand_price,
               toFloat32(0) AS savings_pct, toFloat32(-1) AS interruption_frequency,
               toUInt8(0) AS placement_score, time, date,
               'event' AS observation, 'aws-api' AS source
        FROM \`$CLOUD_DB\`.\`$SPOT_CLOUD_TABLE\` FINAL WHERE $cond FORMAT Native" \
        | ch --query "INSERT INTO \`$DB\`.spot_prices
                      (cloud, region, zone, instance_type, instance_tier, product, price, on_demand_price,
                       savings_pct, interruption_frequency, placement_score, time, date, observation, source)
                      FORMAT Native" || { warn "cloud mirror: $lo .. $hi: the copy failed"; return 1; }

    # The window is a silence in our own feed, so after the copy everything in it is the mirror's
    # and the two counts must agree exactly.
    got="$(ch_query "SELECT count() FROM \`$DB\`.spot_prices FINAL
                     WHERE cloud = 'aws' AND source = 'aws-api' AND $cond")" || return 1
    [ "$got" = "$want" ] || { warn "cloud mirror: $lo .. $hi: $got rows here against the mirror's $want"; return 1; }

    unit="aws-api/cloud/$(echo "$lo" | tr ' ' 'T')"
    ch_query "INSERT INTO \`$DB\`.spot_prices_sources
        (unit, cloud, source, observation, format, rows, bytes, files, first_time, last_time, loaded_at)
        VALUES ('$unit', 'aws', 'aws-api', 'event', 'clickhouse-cloud', $want, 0, 0,
                toDateTime('$first'), toDateTime('$last'), now())" >/dev/null
    log "cloud mirror: $unit: $(printf "%'d" "$want") rows, $first .. $last"
}

# spot_import_cloud - fill every hole the mirror can fill. Resumes an interrupted plan first.
spot_import_cloud() {
    spot_cloud_configured || { warn "no ${SPOT_CLOUD_PREFIX}_CH_* credentials; skipping the Cloud mirror"; return 0; }
    # shellcheck source=../lib/cloud-import.sh
    source "$REPO_ROOT/lib/cloud-import.sh"
    CLOUD_PREFIX="$SPOT_CLOUD_PREFIX"
    local dir="$STATE_DIR/cloud" lo hi
    mkdir -p "$dir"
    if [ -s "$dir/plan" ]; then
        log "cloud mirror: resuming an interrupted plan, $(wc -l < "$dir/plan") window(s) left"
    else
        spot_cloud_plan "$dir" || return 1
    fi
    while [ -s "$dir/plan" ]; do
        IFS=$'\t' read -r lo hi < "$dir/plan"
        spot_cloud_window "$lo" "$hi" || return 1
        sed -i 1d "$dir/plan"
    done
    [ ! -f "$dir/plan.wm" ] || mv "$dir/plan.wm" "$dir/checked"
    rm -f "$dir/plan"
    touch "$dir/last-run"
}
