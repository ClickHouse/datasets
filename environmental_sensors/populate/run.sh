#!/usr/bin/env bash
# runner: machine
# cpu: 16
# memory: 64G
# disk: 500G
# mode: once
# timeout: 240h
# Copies the history to February 2023 month by month (cloud service to August 2021, the S3 mirror after; see lib.sh for why), then loads every later day from the Sensor.Community archive.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$REPO_ROOT/lib/cloud-import.sh"
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws wget curl zstd
CLOUD_PREFIX=SENSORS
cloud_require
create_tables
cd "$WORK_DIR"
m="2015-10-01"
while ! [[ "$SC_LAST_MIRROR_MONTH" < "$m" ]]; do
    sensors_load_month "$m"
    m="$(date_add "$m" '1 MONTH')"
done
sensors_load_days
