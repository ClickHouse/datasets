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

# The structure is declared, not inferred. The first run of this loader died on
# CANNOT_PARSE_NUMBER two thirds of the way through a 9.8 GB file: inference reads a sample,
# commits to a type from the rows that have values, and then meets an empty field - and most
# fields here are empty, because a station reports a handful of the thirty measurements. The 30
# columns below are in the order the file's header gives them.
#
# Empty means null, which is what input_format_csv_empty_as_default = 1 does for a Nullable
# column - its default is NULL. With 0, as this had, ClickHouse tries to parse "" as a number.
#
# The source also has a column named "Cloud Amount" with a space in it, and writes -99.8 as a
# "no reading" sentinel in the two precipitation columns.
TW_STRUCTURE="StationId String, MeasuredDate String,
    StnPres Nullable(Float32), Tx Nullable(Float32), RH Nullable(Float32), WS Nullable(Float32),
    WD Nullable(Float32), WSGust Nullable(Float32), WDGust Nullable(Float32), Precp Nullable(Float32),
    GloblRad Nullable(Float32), TxSoil0cm Nullable(Float32), TxSoil5cm Nullable(Float32),
    TxSoil20cm Nullable(Float32), TxSoil50cm Nullable(Float32), TxSoil100cm Nullable(Float32),
    SeaPres Nullable(Float32), Td Nullable(Float32), PrecpHour Nullable(Float32),
    SunShine Nullable(Float32), TxSoil10cm Nullable(Float32), EvapA Nullable(Float32),
    Visb Nullable(Float32), UVI Nullable(Float32), \`Cloud Amount\` Nullable(Float32),
    TxSoil30cm Nullable(Float32), TxSoil200cm Nullable(Float32), TxSoil300cm Nullable(Float32),
    TxSoil500cm Nullable(Float32), VaporPressure Nullable(Float32)"
# Two things the first version of this got wrong, both of which looked like clean loads.
#
# MeasuredDate was read as DateTime, and DateTime begins in 1970. Every reading from 1896 to
# 1969 - 8,954,855 of them, 6.8% of the dataset and the whole reason the archive is called
# 1896-2023 - landed on the epoch, in order, with no error. It is read as a string and parsed
# with parseDateTime64BestEffort now, and the column is DateTime64(0); 114 million of the rows
# carry a time of day, so this is not daily data despite the file name.
#
# The -99.x family is the source's missing-data code - -9991 trace, -9996 no observation,
# -9998 no data, -9999 missing, scaled - and it was nulled out of the two precipitation
# columns only. Tx had 5,004,414 readings of about -99 degrees in it, RH 17,364,472, SunShine
# 10,508,037. Every measurement column goes through nosentinel.
ch_insert_local "$s" "
WITH (x -> if(x > -100 AND x <= -99, NULL, x)) AS nosentinel
SELECT
    StationId,
    assumeNotNull(md) AS MeasuredDate,
    nosentinel(StnPres) AS StnPres,
    nosentinel(SeaPres) AS SeaPres,
    nosentinel(Tx) AS Tx,
    nosentinel(Td) AS Td,
    nosentinel(RH) AS RH,
    nosentinel(WS) AS WS,
    nosentinel(WD) AS WD,
    nosentinel(WSGust) AS WSGust,
    nosentinel(WDGust) AS WDGust,
    nosentinel(Precp) AS Precp,
    nosentinel(PrecpHour) AS PrecpHour,
    nosentinel(SunShine) AS SunShine,
    nosentinel(GloblRad) AS GloblRad,
    nosentinel(TxSoil0cm) AS TxSoil0cm,
    nosentinel(TxSoil5cm) AS TxSoil5cm,
    nosentinel(TxSoil10cm) AS TxSoil10cm,
    nosentinel(TxSoil20cm) AS TxSoil20cm,
    nosentinel(TxSoil50cm) AS TxSoil50cm,
    nosentinel(TxSoil100cm) AS TxSoil100cm,
    nosentinel(TxSoil30cm) AS TxSoil30cm,
    nosentinel(TxSoil200cm) AS TxSoil200cm,
    nosentinel(TxSoil300cm) AS TxSoil300cm,
    nosentinel(TxSoil500cm) AS TxSoil500cm,
    nosentinel(VaporPressure) AS VaporPressure,
    nosentinel(UVI) AS UVI,
    nosentinel(\`Cloud Amount\`) AS CloudAmount,
    nosentinel(EvapA) AS EvapA,
    nosentinel(Visb) AS Visb
FROM (SELECT *, parseDateTime64BestEffortOrNull(MeasuredDate, 0) AS md
      FROM file('daily_weather_preprocessed_1896_2023.csv', CSVWithNames, '$TW_STRUCTURE'))
WHERE md IS NOT NULL" \
    --input_format_csv_empty_as_default 1
replace_from_staging tw_weather "$s"
rm -f daily_weather_preprocessed_1896_2023.csv preprocessed.tar.gz
log "done: $(table_rows tw_weather) rows"
