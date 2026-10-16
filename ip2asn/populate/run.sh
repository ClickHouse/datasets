#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 4h
# Today's snapshot of all three mappings. There is nothing to backfill - none of the three
# publishes a history - so populate and update do the same thing, and the table grows one day at a
# time from whenever this was first run.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables
rc=0
ip2asn_load_iptoasn  || rc=1
ip2asn_load_bgptools || rc=1
# Last month as well as this one: DB-IP publishes a month's file partway through it, and it keeps
# only two, so a run that only ever looked at the current month would miss one on the wrong day.
ip2asn_load_dbip "$(date -u -d "$(date -u +%Y-%m-01) -1 month" +%Y-%m)" || rc=1
ip2asn_load_dbip "$(date -u +%Y-%m)" || rc=1
exit $rc
