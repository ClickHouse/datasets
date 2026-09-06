#!/usr/bin/env bash
# runner: machine
# cpu: 16
# memory: 64G
# disk: 50G
# mode: once
# timeout: 72h
# Loads the coffee shop benchmark from the Iceberg tables in the ClickHouse public bucket. The two
# dimensions are tiny; the fact table comes in three scales and COFFEESHOP_SCALES picks which to load
# (the 5 billion row one is off by default - it is ten times the 500 million row table).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
create_tables
coffeeshop_load coffeeshop_dim_locations dim_locations "$COFFEESHOP_LOCATIONS_SELECT"
coffeeshop_load coffeeshop_dim_products  dim_products  "$COFFEESHOP_PRODUCTS_SELECT"
for scale in $(echo "${COFFEESHOP_SCALES:-500m,1b}" | tr ',' ' '); do
    coffeeshop_load "coffeeshop_fact_sales_$scale" "fact_sales_$scale" "$COFFEESHOP_SALES_SELECT"
done
log "done"
