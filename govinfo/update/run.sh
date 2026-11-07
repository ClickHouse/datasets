#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 8 * * *
# timeout: 12h
# BILLSTATUS is rebuilt whole: a bill's record changes whenever anything happens to it, and
# at 600 MB that is cheaper than working out which of a hundred thousand bills moved.
#
# The text collections are appended to instead, because a published document does not change.
# What does change is the units that are still filling - the sitting congress's bill zips, the
# current month of the Federal Register, the laws signed since yesterday - so those units are
# dropped from the ledger and fetched again, and the loaders skip the rows they already hold.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
create_tables

govinfo_rebuild

# Reopen the units that are still growing. A unit not in the ledger is fetched; the skip
# lists in the loaders mean re-fetching one costs a download and inserts only what is new.
current="$(govinfo_current)"
month="$(date -u +%Y-%m)"
ch_query "ALTER TABLE \`$DB\`.govinfo_units
          DELETE WHERE (collection = 'BILLS' AND startsWith(unit, '$current-'))
                    OR (collection = 'FR'    AND unit = '$month')
                    OR (collection = 'PLAW'  AND unit = '$current')
          SETTINGS mutations_sync = 2"

for collection in BILLS FR STATUTE PLAW; do
    govinfo_backfill "$collection"
done

log "done: $(table_rows govinfo_bills) bills, $(table_rows govinfo_bill_text) bill texts,"
log "      $(table_rows govinfo_fr_documents) Federal Register documents, $(table_rows govinfo_statutes) enacted laws"
