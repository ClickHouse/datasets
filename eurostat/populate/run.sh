#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# The whole dissemination database: about 8,150 datasets, three gigabytes of gzipped TSV, and
# something over a billion observations once the dense matrices are unpivoted and the empty cells
# dropped.
#
# Resumable at the dataset. The staging tables and the file cache survive a failure, and a second
# run skips every dataset whose `last data change` is already recorded as parsed.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl gzip
eurostat_run
