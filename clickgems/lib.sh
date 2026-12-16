# ClickGems (https://clickgems.clickhouse.com) keeps RubyGems.org's CDN download logs on the same
# ClickHouse Cloud service as ClickPy - CLICKPY_CH_* in config.env - in the database `rubygems`.
# Its pipeline writes each hour of Fastly logs as gzipped JSON into a private GCS bucket
# (gs://clickhouse-rubygems/incremental/...; anonymous listing is refused), and an S3Queue table
# loads them into rubygems.downloads. This dataset copies that table and builds the aggregates here.
#
# rubygems.downloads_v2 is NOT copied. It is a second copy of the same history that stops on
# 2025-04-03: identical schema, the same rows per day (checked on whole days: same count, same number
# of distinct rows, same nulls), and nothing feeds it. rubygems.downloads holds all of it and goes on.
#
# THE SOURCE IS A PRODUCTION SERVICE, shared with ClickPy and at its memory limit; see
# clickpy/lib.sh. Every read is capped in threads and memory and a unit that fails is retried.
#
# The cleaning this dataset does - and the reason a plain copy is not enough - is the replays: the
# ingestion has loaded some log files more than once. See cg_detect and README.md.

source "$REPO_ROOT/lib/cloud-import.sh"
CLOUD_PREFIX=CLICKPY
CLOUD_DB=rubygems

# ZSTD on the wire, as for ClickPy: the egress is out of GCP.
cg_cloud() {
    cloud_client --network_compression_method "${CLICKGEMS_WIRE:-zstd}" \
        --max_threads "${CLICKGEMS_CLOUD_THREADS:-4}" \
        --max_memory_usage "${CLICKGEMS_CLOUD_MEMORY:-4000000000}" "$@"
}

# The raw columns, in our order, as the copy selects them by name: the source orders them
# differently (gem, version and platform last) and Native input matches by position.
# client_latitude and client_longitude are strings there ("51.450"); every value of three sampled
# days parsed as a number, and the insert converts them.
CG_RAW_COLUMNS="timestamp, gem, version, platform, request_path, request_query, user_agent, tls_cipher,
    time_elapsed, client_continent, client_country, client_region, client_city, client_latitude,
    client_longitude, client_timezone, client_connection, request, request_host, request_bytes, http2,
    tls, tls_version, response_status, response_text, response_bytes, response_cache, cache_state,
    cache_lastuse, cache_hits, server_region, server_datacenter"

# ClickGems' country code: its countries table keyed by the name with the first letter capitalised.
# Built into a constant once per unit from clickgems_countries, which is copied before any unit runs.
CG_CC="transform(initcap(lowerUTF8(trimBoth(client_country))), _cg_names, _cg_codes, '')"
cg_country_with() {
    printf "WITH (SELECT groupArray(name) FROM \`%s\`.clickgems_countries) AS _cg_names,
                 (SELECT groupArray(code) FROM \`%s\`.clickgems_countries) AS _cg_codes" "$DB" "$DB"
}

# The aggregates, as <table>|<built from>|<SELECT list>|<GROUP BY>, in the shape of ClickGems'
# materialized views of the same names (see each .sql). Built per unit from the unit's cleaned raw
# rows; only the three finest read the raw rows, the rest are sums over one of those. Order matters.
CG_AGGS=(
    "clickgems_downloads_per_day_by_version_by_platform_by_country|raw|toDate(timestamp) AS date, gem, version, platform, $CG_CC AS country_code, client_country, count() AS count|date, gem, version, platform, country_code, client_country"
    "clickgems_downloads_per_day_by_version_by_ruby_by_country|raw|toDate(timestamp) AS date, gem, version, user_agent.ruby AS ruby, $CG_CC AS country_code, client_country, count() AS count|date, gem, version, ruby, country_code, client_country"
    "clickgems_downloads_per_day_by_version_by_system_by_country|raw|toDate(timestamp) AS date, gem, version, user_agent.platform.os AS system, $CG_CC AS country_code, client_country, count() AS count|date, gem, version, system, country_code, client_country"
    "clickgems_downloads_per_day_by_version_by_platform|clickgems_downloads_per_day_by_version_by_platform_by_country|date, gem, version, platform, sum(count) AS count|date, gem, version, platform"
    "clickgems_downloads_per_day_by_version_by_ruby|clickgems_downloads_per_day_by_version_by_ruby_by_country|date, gem, version, ruby, sum(count) AS count|date, gem, version, ruby"
    "clickgems_downloads_per_day_by_version_by_system|clickgems_downloads_per_day_by_version_by_system_by_country|date, gem, version, system, sum(count) AS count|date, gem, version, system"
    "clickgems_downloads_per_day_by_version_by_country|clickgems_downloads_per_day_by_version_by_platform_by_country|date, gem, version, country_code, client_country, sum(count) AS count|date, gem, version, country_code, client_country"
    "clickgems_downloads_per_day_by_version|clickgems_downloads_per_day_by_version_by_platform|date, gem, version, sum(count) AS count|date, gem, version"
    "clickgems_downloads_per_day|clickgems_downloads_per_day_by_version|date, gem, sum(count) AS count|date, gem"
)

# Rebuilt whole from the daily tables at the end of populate and after every update: a total has
# no date, so a unit's share of it could be neither verified nor repaired by range.
CG_TOTALS=(
    "clickgems_downloads_by_version|clickgems_downloads_per_day_by_version|gem, version, sum(count) AS count|gem, version"
    "clickgems_downloads_per_month|clickgems_downloads_per_day|toStartOfMonth(date) AS month, gem, sum(count) AS count|month, gem"
    "clickgems_downloads_total|clickgems_downloads_per_day|gem, sum(count) AS count|gem"
    "clickgems_downloads_max_min|clickgems_downloads_per_day|gem, max(date) AS max_date, min(date) AS min_date|gem"
)

# A unit is a half-open range of gem and a closed range of days, as four fields with `-` for open:
# <lo hex> <hi hex> <from> <to>. <dexpr> is how the table at hand spells the day: the raw tables
# (here and at the source) have only `timestamp`, and both key on it, so toDate(timestamp) is a
# primary key condition on either side; the aggregates have `date`.
cg_cond() {
    local lo="$1" hi="$2" dlo="$3" dhi="$4" dexpr="${5:-toDate(timestamp)}" c=""
    [ "$lo" = - ] || c="$c AND gem >= unhex('$lo')"
    [ "$hi" = - ] || c="$c AND gem < unhex('$hi')"
    [ "$dlo" = - ] || c="$c AND $dexpr >= '$dlo'"
    [ "$dhi" = - ] || c="$c AND $dexpr <= '$dhi'"
    c="${c# AND }"
    printf '%s' "${c:-1}"
}
# cg_source_cond <unit fields>: the condition for the unit at the source. With CG_SKIP_PARTS set (a
# quoted, comma-separated list of the source's parts that lack the order_by_time projection) and both
# days given, the days are also written as a timestamp range and those parts are left out, so the
# projection answers the whole read: two days across every gem then take 3 seconds instead of more
# than 30 minutes (update/run.sh says why). Only for units whose days are newer than those parts.
cg_source_cond() {
    local c; c="$(cg_cond "$@")"
    if [ -n "${CG_SKIP_PARTS:-}" ] && [ "$3" != - ] && [ "$4" != - ]; then
        c="$c AND timestamp >= '$3 00:00:00' AND timestamp < '$(date -u -d "$4 + 1 day" +%F) 00:00:00' AND _part NOT IN ($CG_SKIP_PARTS)"
    fi
    printf '%s' "$c"
}
cg_cond_for() { # <table> <unit fields...>
    local t="$1"; shift
    case "$t" in clickgems_downloads) cg_cond "$@" ;; *) cg_cond "$@" date ;; esac
}

# The planning helpers are clickpy's (cp_pack, cp_split_big, cp_bound), with the same contract:
# contiguous ranges, open at both ends, so every row belongs to exactly one unit whatever the counts
# that shaped them got wrong.
cg_pack() {
    awk -F'\t' -v T="$1" -v D0="$2" -v D1="$3" '
        BEGIN { OFS = "\t"; lo = "-"; acc = 0 }
        $2 >= T {
            if (lo != $1) print lo, $1, D0, D1
            print "BIG", $1, D0, D1
            lo = $1 "00"; acc = 0; next
        }
        acc > 0 && acc + $2 > T { print lo, $1, D0, D1; lo = $1; acc = 0 }
        { acc += $2 }
        END { print lo, "-", D0, D1 }'
}
cg_split_big() {
    awk -F'\t' -v T="$1" '
        BEGIN { OFS = "\t" }
        function flush_last() { if (p != "") print p, p "00", from, "-" }
        $1 != p { flush_last(); p = $1; from = "-"; acc = 0 }
        acc > 0 && acc + $3 > T { print p, p "00", from, prev; from = $2; acc = 0 }
        { acc += $3; prev = $2 }
        END { flush_last() }'
}
cg_bound() {
    awk -F'\t' -v D0="$1" -v D1="$2" 'BEGIN { OFS = "\t" } {
        if ($3 == "-") $3 = D0; if ($4 == "-") $4 = D1; print }'
}

cg_tables() { echo clickgems_downloads; local a; for a in "${CG_AGGS[@]}"; do echo "${a%%|*}"; done; }
CG_WORK_DB="${CLICKGEMS_WORK_DB:-clickgems_work}"
cg_stage() { printf '%s_%s' "$1" "$2"; }
cg_key() { ch_query "SELECT sorting_key FROM system.tables WHERE database = '$DB' AND name = '$1'"; }

# ---------------------------------------------------------------------------------------------
# Replays.
#
# Fastly delivers each hour of logs as several files, each a random share of the hour's requests
# across every gem and datacenter (on 2025-04-15 13:00 one was 6,853 of rake's 35,487 distinct
# rows that hour, from 74 of 84 datacenters, spread over the whole hour). ClickGems' ingestion has
# loaded some of those files more than once - S3Queue in unordered mode with
# s3queue_tracked_files_limit = 2000 forgets files it has processed, and on 2025-04-15 the hour
# 11:00 arrived 15 times over and 12:00 ten times - so every line of such a file is in the table
# k times. Nothing in a row says which file it came from, but the effect is unmistakable at the
# level of an hour: group identical rows, and one multiplicity k holds a large share of the
# groups. Natural repeats - the same CI image fetching the same gem in the same second from the
# same city, with the same byte counts and timing - are real downloads and are rare: under 3.2%
# of an hour's groups for rake in every hour of 2017, and 0.1-0.2% at the volumes of 2024-2026.
#
# So an hour is flagged with factor k when the groups repeated exactly k times are at least
# CLICKGEMS_REPLAY_SHARE of its groups (and at least CLICKGEMS_REPLAY_MIN_GROUPS of them). In a
# flagged hour a group seen n times is kept n / k times, k being the largest of the hour's factors
# that divides n; any other group is kept as it is. A natural repeat that happens to fall in a
# flagged hour with a matching count is then undercounted by one: at the natural rates above that
# is a few hundredths of a percent of a flagged hour, against the hundreds of percent of surplus it
# removes.
#
# For populate, the hours and their factors come from one gem's history, measured once at the
# source (cg_replay_map) - every file holds every popular gem, so one gem sees every replay, and
# the decision is then the same for every unit. Each unit also runs the detection over its own rows
# and adds what it finds (logged); update detects over a whole day of every gem.
CG_REPLAY_SHARE="${CLICKGEMS_REPLAY_SHARE:-0.08}"
CG_REPLAY_MIN_GROUPS="${CLICKGEMS_REPLAY_MIN_GROUPS:-50}"
CG_REPLAY_GEM="${CLICKGEMS_REPLAY_GEM:-rake}"

# cg_detect_sql <from table> <where> -> SELECT hour, factor over the rows of <from>
cg_detect_sql() {
    printf "SELECT h AS hour, toUInt8(n) AS factor FROM (
        SELECT h, n, count() AS g, sum(count()) OVER (PARTITION BY h) AS groups FROM (
            SELECT toDate(timestamp) AS d, toStartOfHour(timestamp) AS h, cityHash64(*) AS x, count() AS n
            FROM %s WHERE %s GROUP BY d, h, x)
        GROUP BY h, n)
    WHERE n BETWEEN 2 AND 255 AND g >= %s AND g >= %s * groups" "$1" "$2" "$CG_REPLAY_MIN_GROUPS" "$CG_REPLAY_SHARE"
}

# cg_replay_map <to date>: the populate map, one month at a time from the source, into
# $STATE_DIR/replays.tsv (hour, factor). Kept in the state dir and reused, like the plan. A month,
# not a year: a year of 2025 exceeded the 4 GB a read may use at the source, in-order aggregation and
# all, while 2017-2024 had gone through a year at a time.
cg_replay_map() {
    local to="$1" f="$STATE_DIR/replays.tsv" m out="$STATE_DIR/replays.d" months
    [ ! -s "$f" ] || return 0
    mkdir -p "$out"
    m="$(cg_cloud --query "SELECT toStartOfMonth(min(date)) FROM \`$CLOUD_DB\`.downloads_per_day WHERE date >= '2000-01-01'")" || return 1
    [ -n "$m" ] || return 1
    months=""
    while [[ ! "$m" > "$to" ]]; do months="$months $m"; m="$(date -u -d "$m + 1 month" +%F)"; done
    for m in $months; do
        [ ! -e "$out/$m.tsv" ] || continue
        log "measuring replays of ${m:0:7} on $CG_REPLAY_GEM"
        cg_cloud --max_execution_time 7200 --query "$(cg_detect_sql "\`$CLOUD_DB\`.downloads" \
            "gem = '$CG_REPLAY_GEM' AND toDate(timestamp) BETWEEN '$m' AND least(toLastDayOfMonth(toDate('$m')), toDate('$to'))")
            ORDER BY hour, factor
            SETTINGS optimize_aggregation_in_order = 1, max_threads = 2, max_block_size = 8192,
                     allow_prefetched_read_pool_for_remote_filesystem = 0 FORMAT TSV" > "$out/$m.tmp" || return 1
        mv "$out/$m.tmp" "$out/$m.tsv"
    done
    cat "$out"/*.tsv > "$f.tmp" && mv "$f.tmp" "$f"
    log "replay map: $(wc -l < "$f") hour-factors over $(cut -f1 "$f" | sort -u | wc -l) hours"
}

# The map, in a table of the work database where the unit queries can join it.
cg_load_replay_map() {
    ch_query "CREATE TABLE IF NOT EXISTS \`$CG_WORK_DB\`.replay_map (hour DateTime, factor UInt8)
              ENGINE = MergeTree ORDER BY (hour, factor) SETTINGS disk = 'default'"
    ch_query "TRUNCATE TABLE \`$CG_WORK_DB\`.replay_map"
    [ ! -s "$STATE_DIR/replays.tsv" ] \
        || ch --query "INSERT INTO \`$CG_WORK_DB\`.replay_map FORMAT TSV" < "$STATE_DIR/replays.tsv"
}

# cg_clean <id> <raw stage> <clean stage> <replays stage>: the raw stage's rows into the clean
# stage, replays undone; what was removed goes into the replays stage. Prints the clean row count.
# An hour neither the map nor this unit's own rows flag passes through untouched, natural repeats
# and all.
cg_clean() {
    local id="$1" raw="$2" clean="$3" rep="$4" hours="${4}_hours" extra n_raw n_clean removed
    local W="\`$CG_WORK_DB\`"
    ch_query "DROP TABLE IF EXISTS $W.\`$hours\`"
    ch_query "CREATE TABLE $W.\`$hours\` (hour DateTime, factor UInt8) ENGINE = MergeTree ORDER BY (hour, factor) SETTINGS disk = 'default'"
    ch_query "INSERT INTO $W.\`$hours\` $(cg_detect_sql "$W.\`$raw\`" 1)
              SETTINGS optimize_aggregation_in_order = 1, max_threads = 4" || return 1
    extra="$(ch_query "SELECT count() FROM $W.\`$hours\` WHERE (hour, factor) NOT IN (SELECT hour, factor FROM $W.replay_map)")" || return 1
    [ "$extra" = 0 ] || warn "unit $id: its own rows flag $extra hour-factors the map does not have: $(ch_query "
        SELECT arrayStringConcat(groupArray(10)(concat(toString(hour), ' x', toString(factor))), ', ')
        FROM $W.\`$hours\` WHERE (hour, factor) NOT IN (SELECT hour, factor FROM $W.replay_map)")"
    ch_query "INSERT INTO $W.\`$hours\` SELECT hour, factor FROM $W.replay_map
              WHERE hour IN (SELECT DISTINCT toStartOfHour(timestamp) FROM $W.\`$raw\`)" || return 1

    # Unflagged hours, as they are.
    ch_query "INSERT INTO $W.\`$clean\` SELECT $CG_RAW_COLUMNS FROM $W.\`$raw\`
              WHERE toStartOfHour(timestamp) NOT IN (SELECT hour FROM $W.\`$hours\`)
              SETTINGS max_threads = 4" || return 1
    # Flagged hours: each group of identical rows, n copies, kept n / k times.
    ch_query "INSERT INTO $W.\`$clean\` SELECT $CG_RAW_COLUMNS FROM (
                  SELECT g.*, arrayMax(arrayConcat([1], arrayFilter(k -> g._n % k = 0, f.fs))) AS _k
                  FROM (SELECT $CG_RAW_COLUMNS, toStartOfHour(timestamp) AS _h, count() AS _n FROM $W.\`$raw\`
                        WHERE _h IN (SELECT hour FROM $W.\`$hours\`) GROUP BY ALL) AS g
                  INNER JOIN (SELECT hour, groupArray(factor) AS fs FROM $W.\`$hours\` GROUP BY hour) AS f ON g._h = f.hour)
              ARRAY JOIN range(intDiv(_n, _k)) AS _copy
              SETTINGS max_threads = 4, join_algorithm = 'hash'" || return 1
    # The same groups as the copy above - by the columns, not by cityHash64(*): the two disagree on
    # values that compare equal but hash differently or the reverse (-0.0 and 0.0, NaN), and a unit
    # then fails clean + removed = raw by a few rows on every attempt (p134, p142, p143, 2026-12-16).
    ch_query "INSERT INTO $W.\`$rep\` SELECT _h AS hour, toUInt8(_k) AS factor, sum(_n - intDiv(_n, _k)) AS rows_removed FROM (
                  SELECT g._h, g._n, arrayMax(arrayConcat([1], arrayFilter(k -> g._n % k = 0, f.fs))) AS _k
                  FROM (SELECT $CG_RAW_COLUMNS, toStartOfHour(timestamp) AS _h, count() AS _n FROM $W.\`$raw\`
                        WHERE _h IN (SELECT hour FROM $W.\`$hours\`) GROUP BY ALL) AS g
                  INNER JOIN (SELECT hour, groupArray(factor) AS fs FROM $W.\`$hours\` GROUP BY hour) AS f ON g._h = f.hour)
              WHERE _k > 1 GROUP BY hour, factor
              SETTINGS max_threads = 4" || return 1
    ch_query "DROP TABLE IF EXISTS $W.\`$hours\`"

    n_raw="$(ch_query "SELECT count() FROM $W.\`$raw\`")"
    n_clean="$(ch_query "SELECT count() FROM $W.\`$clean\`")"
    removed="$(ch_query "SELECT sum(rows_removed) FROM $W.\`$rep\`")"
    [ $(( n_clean + removed )) = "$n_raw" ] \
        || { warn "unit $id: cleaned $n_clean + removed $removed is not the $n_raw raw rows"; return 1; }
    printf '%s' "$n_clean"
}
# ---------------------------------------------------------------------------------------------

# cg_prepare: once per run. The work database on the writer's local disk, and the writer-side
# settings clickpy found its backfill needs (clickpy/lib.sh, cp_prepare, for every measurement).
cg_prepare() {
    local t keep
    ch_query "CREATE DATABASE IF NOT EXISTS \`$CG_WORK_DB\`"
    for t in $(cg_tables) clickgems_downloads_replays; do
        ch_query "ALTER TABLE \`$DB\`.\`$t\` MODIFY SETTING number_of_free_entries_in_pool_to_execute_mutation = 0, min_bytes_for_full_part_storage = 1073741824" \
            --lock_acquire_timeout 30 >/dev/null 2>&1 || warn "$t: could not change its settings now (busy); keeping what it has"
    done
    ch_query "ALTER TABLE \`$DB\`.clickgems_downloads MODIFY SETTING max_bytes_to_merge_at_max_space_in_pool = 5368709120, max_avg_part_size_for_too_many_parts = 268435456" \
        --lock_acquire_timeout 30 >/dev/null 2>&1 || warn "clickgems_downloads: could not set the backfill merge settings now (busy)"
    keep="MODIFY SETTING old_parts_lifetime = 600"
    [ -z "$(state_get populated)" ] || keep="RESET SETTING old_parts_lifetime"
    for t in $(ch_query "SELECT name FROM system.tables WHERE database = '$DB' AND name LIKE 'clickgems\\_%'
                         AND engine LIKE '%MergeTree' AND name NOT LIKE '%staging%'"); do
        ch_query "ALTER TABLE \`$DB\`.\`$t\` $keep" --lock_acquire_timeout 30 >/dev/null 2>&1 || true
    done
    cg_load_replay_map
}

# cg_load_unit <id> <lo> <hi> <from> <to>
#
# clickpy's cp_load_unit with a cleaning step between the copy and the aggregates:
#
#   copy:   the raw rows into a local stage, counted against the source exactly; cleaned into a
#           second stage (cg_clean), whose count plus the rows removed must equal the first; every
#           aggregate built from the clean stage and checked to sum to it. Marked VERIFIED.
#   insert: whatever an interrupted attempt left in a table is deleted, the stages go in, every
#           table's range is counted against its stage. Marked DONE; the stages are dropped.
#
# See clickpy/lib.sh for why stages are local, why the raw rows go in as two big slices, and why a
# retry deletes rather than relying on insert_deduplication_token.
cg_load_unit() {
    local id="$1" lo="$2" hi="$3" dlo="$4" dhi="$5"
    local done_dir="$STATE_DIR/units.done.d" ok_dir="$STATE_DIR/units.verified.d" in_dir="$STATE_DIR/units.inserted.d"
    local cond raw clean rep want got t s spec sel grp have from key W="\`$CG_WORK_DB\`"
    mkdir -p "$done_dir" "$ok_dir" "$in_dir"
    [ ! -e "$done_dir/$id" ] || return 0
    cond="$(cg_cond "$lo" "$hi" "$dlo" "$dhi")"
    raw="$(cg_stage raw "$id")"
    clean="$(cg_stage clickgems_downloads "$id")"
    rep="$(cg_stage clickgems_downloads_replays "$id")"

    if [ ! -e "$ok_dir/$id" ]; then
        have="$(ch_query "SELECT count() FROM \`$DB\`.clickgems_downloads WHERE $cond")" || return 1
        [ "$have" = 0 ] || die "unit $id ($cond): clickgems_downloads already has $have rows in a range not marked verified - a lost state dir or a second run; refusing to copy it again"
        for t in raw $(cg_tables) clickgems_downloads_replays; do ch_query "DROP TABLE IF EXISTS $W.\`$(cg_stage "$t" "$id")\`"; done

        want="$(cg_cloud --query "SELECT count() FROM \`$CLOUD_DB\`.downloads WHERE $(cg_source_cond "$lo" "$hi" "$dlo" "$dhi")")" || return 1
        [ -n "$want" ] || return 1
        if [ "$want" = 0 ]; then touch "$done_dir/$id"; return 0; fi

        # Local, plain MergeTree in each table's order, never merged (see clickpy).
        for t in $(cg_tables) clickgems_downloads_replays; do
            key="$(cg_key "$t")"; [ -n "$key" ] || { warn "no sorting key for $t"; return 1; }
            ch_query "CREATE TABLE $W.\`$(cg_stage "$t" "$id")\` ENGINE = MergeTree ORDER BY ($key)
                      SETTINGS disk = 'default', max_bytes_to_merge_at_max_space_in_pool = 1, max_bytes_to_merge_at_min_space_in_pool = 1
                      EMPTY AS SELECT * FROM \`$DB\`.\`$t\`" || return 1
        done
        ch_query "CREATE TABLE $W.\`$raw\` ENGINE = MergeTree ORDER BY (gem, timestamp)
                  SETTINGS disk = 'default', max_bytes_to_merge_at_max_space_in_pool = 1, max_bytes_to_merge_at_min_space_in_pool = 1
                  EMPTY AS SELECT * FROM \`$DB\`.clickgems_downloads" || return 1

        # CLICKGEMS_READ_STREAMS connections, each a range of the source's (gem, date), cut at equal
        # shares of the source's per-day counts; the total is checked against the source exactly.
        local cuts=() k nst="${CLICKGEMS_READ_STREAMS:-3}" sub pids=() p failed=0
        if [ "$nst" -gt 1 ]; then
            mapfile -t cuts < <(cg_cloud --query "
                SELECT hex(m.1), m.2 FROM (
                    SELECT intDiv(run * $nst - 1, tot) AS b, max((g, d)) AS m FROM (
                        SELECT g, d, sum(c) OVER (ORDER BY g, d ROWS UNBOUNDED PRECEDING) AS run, sum(c) OVER () AS tot
                        FROM (SELECT gem AS g, date AS d, sum(count) AS c FROM \`$CLOUD_DB\`.downloads_per_day
                              WHERE $(cg_cond "$lo" "$hi" "$dlo" "$dhi" date) GROUP BY g, d))
                    GROUP BY b HAVING b < $nst - 1 ORDER BY b)
                FORMAT TSV") || cuts=()
        fi
        for (( k = 0; k <= ${#cuts[@]}; k++ )); do
            sub="$(cg_source_cond "$lo" "$hi" "$dlo" "$dhi")"
            [ "$k" = 0 ] || sub="$sub AND (gem, toDate(timestamp)) > (unhex('${cuts[k-1]%%$'\t'*}'), toDate('${cuts[k-1]#*$'\t'}'))"
            [ "$k" = ${#cuts[@]} ] || sub="$sub AND (gem, toDate(timestamp)) <= (unhex('${cuts[k]%%$'\t'*}'), toDate('${cuts[k]#*$'\t'}'))"
            ( CLICKGEMS_CLOUD_THREADS="${CLICKGEMS_STREAM_THREADS:-2}" \
                cg_cloud --query "SELECT $CG_RAW_COLUMNS FROM \`$CLOUD_DB\`.downloads WHERE $sub FORMAT Native" \
                | ch --max_insert_threads 1 --min_insert_block_size_rows 0 \
                     --min_insert_block_size_bytes "${CLICKGEMS_INSERT_BLOCK_BYTES:-536870912}" \
                     --query "INSERT INTO $W.\`$raw\` FORMAT Native" ) </dev/null &
            pids+=("$!")
        done
        for p in "${pids[@]}"; do wait "$p" || failed=1; done
        [ "$failed" = 0 ] || { warn "unit $id: the copy failed (one of ${#pids[@]} streams)"; return 1; }
        got="$(ch_query "SELECT count() FROM $W.\`$raw\`")"
        [ "$got" = "$want" ] || { warn "unit $id: copied $got rows in ${#pids[@]} streams, the source has $want"; return 1; }

        got="$(cg_clean "$id" "$raw" "$clean" "$rep")" || return 1
        [ "$got" = "$want" ] || log "unit $id: $(printf "%'d" $(( want - got ))) replayed rows removed of $(printf "%'d" "$want")"
        ch_query "DROP TABLE IF EXISTS $W.\`$raw\`"

        local built=" raw " wave todo=("${CG_AGGS[@]}") rest
        while [ ${#todo[@]} -gt 0 ]; do
            wave=(); rest=()
            for spec in "${todo[@]}"; do
                IFS='|' read -r t from sel grp <<<"$spec"
                if [[ "$built" == *" $from "* ]]; then wave+=("$spec"); else rest+=("$spec"); fi
            done
            [ ${#wave[@]} -gt 0 ] || { warn "unit $id: aggregates left whose source is never built: ${rest[*]%%|*}"; return 1; }
            pids=(); failed=0
            for spec in "${wave[@]}"; do
                IFS='|' read -r t from sel grp <<<"$spec"
                [ "$from" = raw ] && from="$clean" || from="$(cg_stage "$from" "$id")"
                ch_query "INSERT INTO $W.\`$(cg_stage "$t" "$id")\` $(cg_country_with) SELECT $sel FROM $W.\`$from\` GROUP BY $grp
                          SETTINGS optimize_aggregation_in_order = 1, max_threads = 4" </dev/null &
                pids+=("$!")
            done
            for p in "${pids[@]}"; do wait "$p" || failed=1; done
            [ "$failed" = 0 ] || { warn "unit $id: building an aggregate failed"; return 1; }
            for spec in "${wave[@]}"; do
                t="${spec%%|*}"
                have="$(ch_query "SELECT sum(count) FROM $W.\`$(cg_stage "$t" "$id")\`")"
                [ "$have" = "$got" ] || { warn "unit $id: $t sums to $have, the clean rows are $got"; return 1; }
                built="$built$t "
            done
            todo=("${rest[@]}")
        done
        for t in $(cg_tables) clickgems_downloads_replays; do rm -f "${in_dir:?}/${id:?}.$t"; done
        local n_sl="${CLICKGEMS_SLICES:-2}"
        printf '%s\n' "${CLICKGEMS_SLICE_PART_ROWS:-4194304}" > "$ok_dir/$id.rows"
        {
            printf '%s\n' "$got"
            [ "$n_sl" -le 1 ] || ch_query "
                SELECT hex(gem), timestamp FROM (
                    SELECT gem, timestamp, rowNumberInAllBlocks() AS r
                    FROM (SELECT gem, timestamp FROM $W.\`$clean\` ORDER BY gem, timestamp))
                WHERE r IN (SELECT intDiv($got * number, $n_sl) FROM numbers(1, $n_sl - 1))
                ORDER BY gem, timestamp FORMAT TSV"
        } > "$ok_dir/$id.tmp" || { warn "unit $id: could not cut the raw rows into slices"; return 1; }
        mv "$ok_dir/$id.tmp" "$ok_dir/$id"
    fi

    got="$(head -1 "$ok_dir/$id")"
    local jobs_list=() b=() slice_rows before e
    slice_rows="$(cat "$ok_dir/$id.rows" 2>/dev/null || echo 4194304)"
    mapfile -t b < <(tail -n +2 "$ok_dir/$id")

    for t in $(cg_tables) clickgems_downloads_replays; do
        [ ! -e "$in_dir/$id.$t" ] || continue
        s="$(cg_stage "$t" "$id")"
        e="$(ch_query "EXISTS TABLE $W.\`$s\`")" || return 1
        [ "$e" = 1 ] || die "unit $id: verified, but its stage $CG_WORK_DB.$s is gone; $t may hold part of the unit - repair by hand"
        # Keyed by hour, which units share, so a unit's replay rows cannot be found by range: they
        # go in last, once, after everything else is verified (below).
        [ "$t" != clickgems_downloads_replays ] || continue
        before="$(ch_query "SELECT count() FROM \`$DB\`.\`$t\` WHERE $(cg_cond_for "$t" "$lo" "$hi" "$dlo" "$dhi")")" || return 1
        [ -n "$before" ] || return 1
        if [ "$before" != 0 ]; then
            warn "unit $id: $t holds $before rows of the unit from an interrupted attempt; deleting them before inserting again"
            ch_query "DELETE FROM \`$DB\`.\`$t\` WHERE $(cg_cond_for "$t" "$lo" "$hi" "$dlo" "$dhi") SETTINGS lightweight_deletes_sync = 2" --max_execution_time 0 || return 1
            before="$(ch_query "SELECT count() FROM \`$DB\`.\`$t\` WHERE $(cg_cond_for "$t" "$lo" "$hi" "$dlo" "$dhi")")" || return 1
            [ "$before" = 0 ] || { warn "unit $id: $t still holds $before rows of the unit after the DELETE"; return 1; }
        fi
        if [ "$t" != clickgems_downloads ] || [ ${#b[@]} -eq 0 ]; then
            jobs_list+=("$t||${CLICKGEMS_PART_ROWS:-8388608}")
        else
            for (( k = 0; k <= ${#b[@]}; k++ )); do
                local c=""
                [ "$k" = 0 ] || c="(gem, timestamp) >= (unhex('${b[k-1]%%$'\t'*}'), toDateTime('${b[k-1]#*$'\t'}'))"
                [ "$k" = ${#b[@]} ] || c="${c:+$c AND }(gem, timestamp) < (unhex('${b[k]%%$'\t'*}'), toDateTime('${b[k]#*$'\t'}'))"
                jobs_list+=("$t|$c|$slice_rows")
            done
        fi
    done

    local spec_j where rows pids=() p alive failed=0
    for spec_j in "${jobs_list[@]}"; do
        IFS='|' read -r t where rows <<<"$spec_j"
        while :; do
            alive=0; for p in "${pids[@]}"; do ! kill -0 "$p" 2>/dev/null || alive=$((alive + 1)); done
            [ "$alive" -ge "${CLICKGEMS_INSERT_PARALLEL:-4}" ] || break
            sleep 2
        done
        s="$(cg_stage "$t" "$id")"; key="$(cg_key "$t")"
        ch_query "INSERT INTO \`$DB\`.\`$t\` SELECT * FROM $W.\`$s\` ${where:+WHERE $where} ORDER BY $key
                  SETTINGS max_threads = 1, max_insert_threads = 1, max_block_size = 65536, optimize_read_in_order = 1,
                           min_insert_block_size_rows = $rows, min_insert_block_size_bytes = 0, insert_deduplicate = 0" </dev/null &
        pids+=("$!")
    done
    for p in "${pids[@]}"; do wait "$p" || failed=1; done
    [ "$failed" = 0 ] || { warn "unit $id: an insert failed; the next attempt deletes what it left and inserts again"; return 1; }

    for t in $(cg_tables); do
        [ ! -e "$in_dir/$id.$t" ] || continue
        if [ "$t" = clickgems_downloads ]; then
            have="$(ch_query "SELECT count() FROM \`$DB\`.\`$t\` WHERE $cond")" || return 1
        else
            have="$(ch_query "SELECT sum(count) FROM \`$DB\`.\`$t\` WHERE $(cg_cond_for "$t" "$lo" "$hi" "$dlo" "$dhi")")" || return 1
        fi
        [ "$have" = "$got" ] || { warn "unit $id: $t holds [$have] in the unit's range after the insert, the stage $got; the next attempt deletes and inserts again"; return 1; }
        touch "$in_dir/$id.$t"
    done
    # The replays last, one INSERT of one block, and marked straight after. A kill between the two
    # would add them twice on the retry; cg_check_replays compares the table with what the units
    # removed at the end and stops if that happened.
    if [ ! -e "$in_dir/$id.clickgems_downloads_replays" ]; then
        mkdir -p "$STATE_DIR/units.removed.d"
        ch_query "SELECT sum(rows_removed) FROM $W.\`$rep\`" > "$STATE_DIR/units.removed.d/$id" || return 1
        ch_query "INSERT INTO \`$DB\`.clickgems_downloads_replays SELECT * FROM $W.\`$rep\` SETTINGS insert_deduplicate = 0" || return 1
        touch "$in_dir/$id.clickgems_downloads_replays"
    fi
    touch "$done_dir/$id"
    rm -f "${ok_dir:?}/${id:?}" "${ok_dir:?}/${id:?}.rows"
    for t in $(cg_tables) clickgems_downloads_replays; do
        rm -f "${in_dir:?}/${id:?}.$t"
        ch_query "DROP TABLE IF EXISTS $W.\`$(cg_stage "$t" "$id")\`"
    done
}

cg_load_unit_retrying() {
    local n
    for n in 1 2 3 4; do
        cg_load_unit "$@" && return 0
        warn "unit $1: attempt $n failed; retrying in $(( n * 120 )) s"
        sleep $(( n * 120 ))
    done
    return 1
}

# cg_run_units <units file> <parallel> <prefix>: as clickpy's cp_run_units. Ids are positions, so
# the file must never change once a unit of it has run.
cg_run_units() {
    local f="$1" par="$2" prefix="$3" i lo hi dlo dhi n_total n_done lines=()
    mapfile -t lines < "$f"
    n_total=${#lines[@]}
    for (( i = 1; i <= n_total; i++ )); do
        [ ! -e "$STATE_DIR/units.done.d/$prefix$i" ] || continue
        IFS=$'\t' read -r lo hi dlo dhi <<<"${lines[i-1]}"
        while [ "$(jobs -rp | wc -l)" -ge "$par" ]; do wait -n || true; done
        ( cg_load_unit_retrying "$prefix$i" "$lo" "$hi" "$dlo" "$dhi" \
            && log "unit $prefix$i/$n_total done: $(cg_cond "$lo" "$hi" "$dlo" "$dhi" | cut -c1-160)" \
            || warn "unit $prefix$i: gave up after four attempts" ) </dev/null &
    done
    wait
    n_done=0
    for (( i = 1; i <= n_total; i++ )); do [ ! -e "$STATE_DIR/units.done.d/$prefix$i" ] || n_done=$((n_done + 1)); done
    [ "$n_done" = "$n_total" ] || { warn "$n_done of $n_total units of $prefix done"; return 1; }
}

# cg_check_replays: clickgems_downloads_replays against what the units say they removed. A unit
# killed between its replays insert and its mark would leave a difference; that is the one repair
# this load cannot do by itself, so it stops and says so.
cg_check_replays() {
    local want have
    want="$(cat "$STATE_DIR"/units.removed.d/* 2>/dev/null | awk '{ s += $1 } END { print s + 0 }')"
    have="$(ch_query "SELECT sum(rows_removed) FROM \`$DB\`.clickgems_downloads_replays")"
    [ "${have:-0}" = "$want" ] || die "clickgems_downloads_replays sums to ${have:-0}, the units removed $want; rebuild it from the units' stages or by re-running cg_detect over the affected hours"
}

# cg_rebuild_totals: CG_TOTALS, rebuilt whole from the daily tables after checking the daily table
# sums to the raw table.
cg_rebuild_totals() {
    local raw_rows day_rows spec t from sel grp have
    raw_rows="$(table_rows clickgems_downloads)"
    day_rows="$(ch_query "SELECT sum(count) FROM \`$DB\`.clickgems_downloads_per_day")"
    [ "$day_rows" = "$raw_rows" ] || die "clickgems_downloads_per_day sums to $day_rows, clickgems_downloads holds $raw_rows; not rebuilding the totals from it"
    for spec in "${CG_TOTALS[@]}"; do
        IFS='|' read -r t from sel grp <<<"$spec"
        create_staging "$t" >/dev/null
        ch_query "INSERT INTO \`$DB\`.\`${t}_staging\` SELECT $sel FROM \`$DB\`.\`$from\` GROUP BY $grp
                  SETTINGS max_threads = 8" || die "rebuilding $t failed"
        if [ "$t" = clickgems_downloads_max_min ]; then
            have="$(ch_query "SELECT (SELECT count() FROM \`$DB\`.\`${t}_staging\`) = (SELECT count() FROM \`$DB\`.clickgems_downloads_total)")"
            [ "$have" = 1 ] || die "$t: not one row per gem of clickgems_downloads_total"
        else
            have="$(ch_query "SELECT sum(count) FROM \`$DB\`.\`${t}_staging\`")"
            [ "$have" = "$raw_rows" ] || die "$t sums to $have, clickgems_downloads holds $raw_rows"
        fi
        replace_from_staging "$t"
        log "$t rebuilt: $(printf "%'d" "$(table_rows "$t")") rows"
    done
}

# cg_copy_small <source table> <our table>: a small table of the source, replaced whole; the count
# is taken after the copy, and a mismatch is one retry.
cg_copy_small() {
    local src="$1" dst="$2" sel="${3:-*}" want got try
    for try in 1 2; do
        create_staging "$dst" >/dev/null
        cg_cloud --query "SELECT $sel FROM \`$CLOUD_DB\`.\`$src\` FORMAT Native" \
            | ch --query "INSERT INTO \`$DB\`.\`${dst}_staging\` FORMAT Native" || die "copying $src failed"
        want="$(cg_cloud --query "SELECT count() FROM \`$CLOUD_DB\`.\`$src\`")" || die "counting $src at the source failed"
        got="$(table_rows "${dst}_staging")"
        [ "$got" = "$want" ] && break
        warn "$src: copied $got rows, the source now has $want; once more"
    done
    [ "$got" = "$want" ] || die "$src: copied $got rows, the source has $want"
    replace_from_staging "$dst"
    log "$dst: $(printf "%'d" "$got") rows"
}

# cg_refresh_dumps: clickgems_gem_downloads, clickgems_rubygems and clickgems_versions from
# github.com/rubygems/rubygems-org-db-dumps, straight from GitHub as ClickGems itself loads them.
#
# The parts are listed through the GitHub API rather than globbed, and every one is read: a glob
# over part_{0..100} silently skips whatever is missing (http_skip_not_found_url_for_globs), so a
# truncated export would load as a smaller table. A part is a fixed range of ids, empty ones are not
# written, and every row's id must fall inside its part's range - which is checked.
CG_DUMP_REPO="rubygems/rubygems-org-db-dumps"
CG_DUMP_TABLES=("gem_downloads|1000000" "rubygems|100000" "versions|50000")
cg_refresh_dumps() {
    local spec t per dst parts urls n_parts bad got dump
    dump="$(curl -fsSL "https://raw.githubusercontent.com/$CG_DUMP_REPO/refs/heads/main/DUMP")" || die "could not read $CG_DUMP_REPO/DUMP"
    if [ "$dump" = "$(state_get dump)" ] && [ "${CLICKGEMS_FORCE_DUMPS:-0}" != 1 ] \
        && [ "$(table_rows clickgems_versions)" != 0 ]; then
        log "rubygems.org dump $dump already loaded"
        return 0
    fi
    for spec in "${CG_DUMP_TABLES[@]}"; do
        IFS='|' read -r t per <<<"$spec"
        dst="clickgems_$t"
        parts="$(curl -fsSL "https://api.github.com/repos/$CG_DUMP_REPO/contents/tables/$t" \
            | jq -r '.[] | select(.name | test("^part_[0-9]+\\.csv$")) | .name' | sort -V)" || die "could not list tables/$t"
        n_parts="$(grep -c . <<<"$parts")"
        [ "$n_parts" -gt 0 ] || die "tables/$t lists no parts"
        create_staging "$dst" >/dev/null
        for p in $parts; do
            curl -fsSL --retry 5 "https://raw.githubusercontent.com/$CG_DUMP_REPO/refs/heads/main/tables/$t/$p" \
                | ch --format_csv_null_representation "" --input_format_csv_empty_as_default 0 --input_format_null_as_default 0 \
                     --date_time_input_format best_effort --input_format_csv_detect_header 0 \
                     --query "INSERT INTO \`$DB\`.\`${dst}_staging\` SELECT * REPLACE (toUInt32(id) AS id) FROM input() FORMAT CSVWithNames" \
                || die "loading tables/$t/$p failed"
        done
        bad="$(ch_query "SELECT count() - uniqExact(id) FROM \`$DB\`.\`${dst}_staging\`")"
        [ "$bad" = 0 ] || die "$dst: $bad duplicate ids across the parts of tables/$t"
        # Every id inside the range of a part that was listed: a row outside means the parts are
        # not what FORMAT.md says, and the listing cannot then vouch for completeness.
        bad="$(ch_query "SELECT count() FROM \`$DB\`.\`${dst}_staging\`
                         WHERE intDiv(id, $per) NOT IN ($(sed 's/[^0-9]//g' <<<"$parts" | paste -sd,))")"
        [ "$bad" = 0 ] || die "$dst: $bad ids outside the ranges of the $n_parts listed parts of tables/$t"
        got="$(table_rows "${dst}_staging")"
        replace_from_staging "$dst"
        log "$dst: $(printf "%'d" "$got") rows from $n_parts parts of dump $dump"
    done
    state_set dump "$dump"
}
