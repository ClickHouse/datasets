#!/usr/bin/env bash
# runner: machine
# cpu: 8
# memory: 16G
# disk: 20G
# mode: cron
# schedule: 30 6 * * 2
# timeout: 72h
# Common Crawl publishes a crawl about once a month (its columnar index a few days after the crawl
# ends) and a web graph release every month or two. Once a week is enough to pick both up: the
# same cycle as the populate, which loads whatever the ledgers do not have yet - a new crawl is
# ~900 files, two to three days over HTTPS. While the populate is still running this exits at
# once, because the two share the dataset's write lock.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3 gzip
create_tables

[ "${CCI_SKIP_RANKS:-0}" = 1 ] || cci_run_ranks
[ "${CCI_SKIP_INDEX:-0}" = 1 ] || cci_run_index

log "done: $(table_rows common_crawl_index) captures, $(table_rows common_crawl_host_ranks) host ranks, $(table_rows common_crawl_domain_ranks) domain ranks"
