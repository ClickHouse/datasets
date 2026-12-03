#!/usr/bin/env bash
# runner: machine
# cpu: 8
# memory: 16G
# disk: 20G
# mode: once
# timeout: 240h
# Every crawl of Common Crawl's columnar URL index since 2013 - ~99,300 Parquet files, ~33 TB,
# ~400 billion rows - plus the host and domain ranks of every web graph release since 2017.
# Resumable from the ledgers at any point; at the default two downloads at a time the index takes
# weeks over HTTPS (see the README), so a run that reaches its timeout is simply started again.
#
#   CCI_JOBS (2), CCI_FILES_PER_UNIT (20), CCI_TRANSPORT (auto|https|s3)
#   CCI_CRAWLS, CCI_SUBSETS, CCI_MAX_UNITS, CCI_RELEASES, CCI_SKIP_RANKS, CCI_SKIP_INDEX: smoke tests
#
#   populate/run.sh --unit <unit file>    one unit of files (what the workers run)
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
if [ "${1:-}" = --unit ]; then
    cci_load_unit "$2"
    exit
fi
ensure_prereqs clickhouse curl python3 gzip
create_tables

# The ranks (a day, one connection) and the index (weeks, CCI_JOBS connections) side by side, so
# that neither one's failure holds up the other; the run fails at the end if either did.
cci_run_all

log "done: $(table_rows common_crawl_index) captures, $(table_rows common_crawl_host_ranks) host ranks, $(table_rows common_crawl_domain_ranks) domain ranks"
