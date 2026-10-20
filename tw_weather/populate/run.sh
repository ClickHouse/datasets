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

# THE STRUCTURE IS DECLARED, NOT INFERRED. The first run of this loader died on
# CANNOT_PARSE_NUMBER two thirds of the way through a 9.8 GB file: inference reads a sample,
# commits to a type from the rows that have values, and then meets an empty field - and most
# fields here are empty, because a station reports a handful of the thirty measurements. The 30
# columns below are in the order the file's header gives them.
#
# EMPTY MEANS NULL, which is what input_format_csv_empty_as_default = 1 does for a Nullable
# column - its default is NULL. With 0, as this had, ClickHouse tries to parse "" as a number.
#
# The source also has a column named "Cloud Amount" with a space in it, and writes -99.8 as a
# "no reading" sentinel in the two precipitation columns.
TW_STRUCTURE="StationId String, MeasuredDate DateTime,
    StnPres Nullable(Float32), Tx Nullable(Float32), RH Nullable(Float32), WS Nullable(Float32),
    WD Nullable(Float32), WSGust Nullable(Float32), WDGust Nullable(Float32), Precp Nullable(Float32),
    GloblRad Nullable(Float32), TxSoil0cm Nullable(Float32), TxSoil5cm Nullable(Float32),
    TxSoil20cm Nullable(Float32), TxSoil50cm Nullable(Float32), TxSoil100cm Nullable(Float32),
    SeaPres Nullable(Float32), Td Nullable(Float32), PrecpHour Nullable(Float32),
    SunShine Nullable(Float32), TxSoil10cm Nullable(Float32), EvapA Nullable(Float32),
    Visb Nullable(Float32), UVI Nullable(Float32), \`Cloud Amount\` Nullable(Float32),
    TxSoil30cm Nullable(Float32), TxSoil200cm Nullable(Float32), TxSoil300cm Nullable(Float32),
    TxSoil500cm Nullable(Float32), VaporPressure Nullable(Float32)"
ch_insert_local "$s" "
    SELECT * EXCEPT \`Cloud Amount\` REPLACE (nullIf(Precp, -99.8) AS Precp, nullIf(PrecpHour, -99.8) AS PrecpHour), \`Cloud Amount\` AS CloudAmount
    FROM file('daily_weather_preprocessed_1896_2023.csv', CSVWithNames, '$TW_STRUCTURE')" \
    --input_format_csv_empty_as_default 1
replace_from_staging tw_weather "$s"
rm -f daily_weather_preprocessed_1896_2023.csv preprocessed.tar.gz
log "done: $(table_rows tw_weather) rows"
