#!/usr/bin/env bash
# runner: inline
# The backfill: every issue, pull request and discussion of every public repository of the
# organization, with everything under it, and the profiles of everyone in them.
#
# Resumable at every level. A repository that finished is skipped; one that did not continues
# from the page it was on (collect.py keeps the cursor). Rows are inserted as the collector writes
# them, and every table is keyed so that reading something twice changes nothing.
#
# Takes days for the organization (ClickHouse/ClickHouse alone has ~140,000 issues and PRs) and
# must outlive the session that starts it, so run it as a unit:
#   sudo systemd-run --uid=ubuntu --unit=clickhouse_github-populate --working-directory=$PWD \
#       lib/run.sh clickhouse_github populate
# Arguments are passed to `collect.py crawl --full` (e.g. --repos ClickHouse,clickhouse-go).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse python3
pip_install cryptography
source "$DATASET_DIR/lib.sh"
create_tables

chg_insert_ready || true
chg_collect crawl --full "$@"
chg_collect users
log "backfill finished: $(ch_query "SELECT count() FROM $T.clickhouse_github_threads") thread reads, $(ch_query "SELECT count() FROM $T.clickhouse_github_events") events"
