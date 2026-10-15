#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 15 3 * * *
# timeout: 12h
# arXiv publishes on weekdays and OAI-PMH supports incremental harvesting by datestamp, so a
# daily run asks only for what changed since the last one - a few thousand records rather than
# 2.8 million. New source tarballs appear monthly and are picked up by the same ledger.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3 curl
create_tables
# A completed harvest clears its token, so an update starts from `from=<last datestamp>` instead
# of the beginning. Papers are replaced by id, so re-harvesting a day twice is harmless.
from="$(ch_query "SELECT ifNull(toString(max(datestamp) - 2), '') FROM \`$DB\`.arxiv_papers" 2>/dev/null)"
[ -z "$from" ] || export ARXIV_FROM="$from"
exec "$DATASET_DIR/populate/run.sh"
