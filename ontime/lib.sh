BTS="https://transtats.bts.gov/PREZIP"
# ontime_load_month <YYYY-MM-01>: downloads the BTS zip for that month, mirrors it, inserts it. Returns 2 if not published.
ontime_load_month() {
    local m="$1" y mo zip
    y="$(sql_scalar "toYear(toDate('$m'))")"; mo="$(sql_scalar "toMonth(toDate('$m'))")"
    zip="On_Time_Reporting_Carrier_On_Time_Performance_1987_present_${y}_${mo}.zip"
    curl -fsSIL -k --max-time 120 "$BTS/$zip" >/dev/null 2>&1 || return 2
    wget -q --no-check-certificate --continue --tries=10 -O "$zip" "$BTS/$zip" || return 2
    r2_upload "$zip" "$(r2_raw_prefix "$zip")"
    # The CSV has a trailing comma and ".00" decimals on integer columns.
    unzip -cq "$zip" '*.csv' | sed 's/\.00//g' \
        | ch --input_format_csv_empty_as_default 1 --input_format_skip_unknown_fields 1 --input_format_with_names_use_header 1 \
             --query "INSERT INTO \`$DB\`.ontime FORMAT CSVWithNames"
    local _rc=$?
    # Keep the status of the work above: cleanup must not become this function's answer.
    # The caller resumes from a cursor it reads out of the table itself, and it already has
    # `elif [ $rc != 0 ]; then die` for a real failure - a branch that could never be reached
    # while a succeeding `rm` reported the whole function a success. So a failed insert was
    # logged as loaded, the loop moved to the next unit, and as soon as one of those landed the
    # cursor was past the failed unit for good: the permanent silent hole a cursor cannot go
    # back for, which is what ledgers were introduced elsewhere to avoid. adsb lost three days
    # to the same masking on 2026-11-30; see adsblol_load_day.
    rm -f "$zip"
    return "$_rc"
}
