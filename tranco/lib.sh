TRANCO_MIRROR="https://clickhouse-public-datasets.s3.amazonaws.com/tranco/original"
# tranco_load_day <YYYY-MM-DD>: returns 2 if no list is available for that day
tranco_load_day() {
    local d="$1" compact pq
    compact="$(sql_scalar "formatDateTime(toDate('$d'), '%Y%m%d')")"; pq="$compact.parquet"
    curl -fsS --max-time 60 "https://tranco-list.eu/api/lists/date/$compact" > response.json || return 2
    [ "$(jq -r .available response.json)" = true ] || return 2
    curl -fsSL --max-time 600 "$(jq -r .download response.json)" \
        | clickhouse local --input-format CSV --structure 'rank UInt32, domain String' --query "SELECT toDate('$d') AS date, rank, domain FROM table INTO OUTFILE '$pq' TRUNCATE FORMAT Parquet"
    r2_upload "$pq" "$(r2_raw_prefix "$pq")"
    ch_insert_local tranco "SELECT date, rank, domain FROM file('$pq')"
    local _rc=$?
    # Keep the status of the work above: cleanup must not become this function's answer.
    # The caller records the unit as loaded when this returns 0, so a `rm` that succeeds
    # after a failed insert turns a lost unit into one that is never retried. adsb lost
    # three days to exactly this on 2026-11-30; see adsblol_load_day.
    rm -f "$pq" response.json
    return "$_rc"
}
