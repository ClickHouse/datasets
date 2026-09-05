#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 20 * * * *
# timeout: 6h
# Loads every hourly GH Archive file after max(file_time): download, mirror to R2, transform, insert.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws wget curl
create_tables
cd "$WORK_DIR"
last="$(ch_query "SELECT max(file_time) FROM \`$DB\`.github_events")"
[ "$last" != "1970-01-01 00:00:00" ] || die "table is empty; run populate first"
t="$(sql_scalar "toDateTime('$last') + INTERVAL 1 HOUR")"
while [ "$(sql_scalar "toDateTime('$t') < now() - INTERVAL 1 HOUR")" = 1 ]; do
    f="$(gha_hour_file "$t")"
    if ! url_exists "$GHA/$f"; then
        if [ "$(sql_scalar "toDateTime('$t') < now() - INTERVAL 3 DAY")" = 1 ]; then
            warn "$f is missing at GH Archive for more than 3 days; inserting an empty marker row to move on"
            ch_query "INSERT INTO \`$DB\`.github_events (file_time, event_type, created_at) VALUES (toDateTime('$t'), 'Event', toDateTime('$t'))"
        else
            log "$f not published yet"; break
        fi
    else
        log "loading $f"
        fetch "$GHA/$f" "$f"
        r2_upload "$f" "$(r2_raw_prefix "gharchive/$(sql_scalar "formatDateTime(toDateTime('$t'), '%Y')")/$f")"
        ch_insert_local github_events "$(gha_select "file('$f', JSONEachRow, '$GHA_STRUCT')" "toDateTime('$t')")" \
            --date_time_input_format best_effort --input_format_allow_errors_ratio 0.01 --input_format_allow_errors_num 1000 \
            --input_format_skip_unknown_fields 1 --input_format_import_nested_json 1 --input_format_null_as_default 1
        rm -f "$f"
    fi
    t="$(sql_scalar "toDateTime('$t') + INTERVAL 1 HOUR")"
done
