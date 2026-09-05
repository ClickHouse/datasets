#!/usr/bin/env bash
# runner: machine
# cpu: 16
# memory: 64G
# disk: 500G
# mode: once
# timeout: 240h
# Backfills whole months from the ClickHouse mirror (one partition per month), then days from the Sensor.Community archive.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws wget curl zstd
create_tables
cd "$WORK_DIR"
files="$(ch_query "SELECT DISTINCT extract(_file, '^(\\d{4}-\\d{2})') FROM s3('$SC_MIRROR/*.csv.zst', NOSIGN, 'One') ORDER BY 1 FORMAT TSV")"
for ym in $files; do
    p="${ym/-/}"
    [ "$(ch_query "SELECT count() FROM system.parts WHERE database = '$DB' AND table = 'sensors' AND active AND partition = '$p'")" = 0 ] || continue
    log "loading month $ym from the mirror"
    s="$(create_staging sensors)"
    ch_query "INSERT INTO \`$DB\`.\`$s\` SELECT sensor_id, if(upper(sensor_type) IN ($SC_TYPES), upper(sensor_type), 'other'), location, lat, lon, timestamp, P1, P2, P0, durP1, ratioP1, durP2, ratioP2, pressure, altitude, pressure_sealevel, temperature, humidity
        FROM s3('$SC_MIRROR/${ym}_*.csv.zst', NOSIGN, 'CSVWithNames', '$SC_STRUCT')
        SETTINGS format_csv_delimiter = ';', input_format_allow_errors_ratio = 0.5, input_format_allow_errors_num = 10000, input_format_parallel_parsing = 0, date_time_input_format = 'best_effort', max_insert_threads = 16"
    ch_query "ALTER TABLE \`$DB\`.sensors REPLACE PARTITION $p FROM \`$DB\`.\`$s\`"; ch_query "DROP TABLE \`$DB\`.\`$s\`"
done
d="$(ch_query "SELECT toDate(max(timestamp)) + 1 FROM \`$DB\`.sensors")"
while [ "$d" \< "$(today_utc)" ]; do
    rc=0; sensors_load_day "$d" || rc=$?
    [ $rc != 2 ] || { log "$d not in the archive"; [ "$(sql_scalar "toDate('$d') < today() - 3")" = 1 ] || break; }
    d="$(date_add "$d" '1 DAY')"
done
