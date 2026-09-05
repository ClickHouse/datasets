#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 96h
# 1. Loads the taxi zone lookup and the 1.3 B row historical trips table (single xz-compressed TSV, slow).
# 2. Loads every monthly TLC parquet file (yellow since 2011, green since 2014, high-volume FHV since 2019); resumable.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws wget curl
create_tables
cd "$WORK_DIR"
full_load nyc_taxi_zones "SELECT LocationID, Borough, Zone, service_zone FROM url('https://d37ci6vzurychx.cloudfront.net/misc/taxi_zone_lookup.csv', CSVWithNames, 'LocationID UInt16, Borough String, Zone String, service_zone String')"
if [ "$(table_rows nyc_taxi_trips)" = 0 ]; then
    log "loading nyc_taxi_trips from the archive (65 GB xz, single stream: several hours)"
    ch_query "INSERT INTO \`$DB\`.nyc_taxi_trips SELECT * FROM s3('https://clickhouse-public-datasets.s3.amazonaws.com/trips_mergetree/tsv/trips_mergetree.tsv.xz', NOSIGN, TSV,
        '$(ch_query "SELECT arrayStringConcat(groupArray(name || ' ' || type), ', ') FROM system.columns WHERE database = '$DB' AND table = 'nyc_taxi_trips'")')
        SETTINGS input_format_allow_errors_ratio = 0.001, input_format_allow_errors_num = 100000, date_time_input_format = 'best_effort'"
    log "nyc_taxi_trips: $(table_rows nyc_taxi_trips) rows"
fi
for kind in yellow green fhvhv; do tlc_catch_up "$kind"; done
