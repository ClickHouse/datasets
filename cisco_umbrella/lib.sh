UMBRELLA="http://s3-us-west-1.amazonaws.com/umbrella-static"
UMBRELLA_MIRROR="https://clickhouse-public-datasets.s3.amazonaws.com/cisco-umbrella/original"
# umbrella_load_day <YYYY-MM-DD>: returns 2 if the list is not (or no longer) available
umbrella_load_day() {
    local d="$1"
    local zip="top-1m-$d.csv.zip" pq="top-1m-$d.parquet"
    url_exists "$UMBRELLA/$zip" || return 2
    fetch "$UMBRELLA/$zip" "$zip"
    clickhouse local --query "SELECT toDate('$d') AS date, c1::UInt32 AS rank, c2 AS domain FROM file('$zip :: *.csv', CSV) INTO OUTFILE '$pq' TRUNCATE FORMAT Parquet"
    r2_upload "$pq" "$(r2_raw_prefix "$pq")"
    ch_insert_local cisco_umbrella "SELECT date, rank, domain FROM file('$pq')"
    local _rc=$?
    # Keep the status of the work above: cleanup must not become this function's answer.
    # The caller resumes from a cursor it reads out of the table itself, and it already has
    # `elif [ $rc != 0 ]; then die` for a real failure - a branch that could never be reached
    # while a succeeding `rm` reported the whole function a success. So a failed insert was
    # logged as loaded, the loop moved to the next unit, and as soon as one of those landed the
    # cursor was past the failed unit for good: the permanent silent hole a cursor cannot go
    # back for, which is what ledgers were introduced elsewhere to avoid. adsb lost three days
    # to the same masking on 2026-11-30; see adsblol_load_day.
    rm -f "$zip" "$pq"
    return "$_rc"
}
