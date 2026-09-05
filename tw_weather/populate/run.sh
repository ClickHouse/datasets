#!/usr/bin/env bash
# runner: inline
# mode: once
# Loads the pre-processed Taiwan weather dataset (132 M rows, 1896-2023).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse aws wget
create_tables
cd "$WORK_DIR"
fetch "https://storage.googleapis.com/taiwan-weather-observaiton-datasets/preprocessed_weather_daily_1896_2023.tar.gz" preprocessed.tar.gz
r2_upload preprocessed.tar.gz "$(r2_raw_prefix preprocessed_weather_daily_1896_2023.tar.gz)"
tar xzf preprocessed.tar.gz
s="$(create_staging tw_weather)"
# The source has a column named "Cloud Amount" (with a space) and "-99.8"-style sentinels for missing precipitation.
ch_insert_local "$s" "
    SELECT * EXCEPT \"Cloud Amount\" REPLACE (nullIf(Precp, -99.8) AS Precp, nullIf(PrecpHour, -99.8) AS PrecpHour), \"Cloud Amount\" AS CloudAmount
    FROM file('daily_weather_preprocessed_1896_2023.csv', CSVWithNames)" \
    --input_format_csv_empty_as_default 0 --schema_inference_make_columns_nullable 1
replace_from_staging tw_weather "$s"
rm -f daily_weather_preprocessed_1896_2023.csv preprocessed.tar.gz
log "done: $(table_rows tw_weather) rows"
