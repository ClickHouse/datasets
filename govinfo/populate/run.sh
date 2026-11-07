#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# Four of govinfo's fifteen bulk collections:
#
#   BILLSTATUS  what every bill was, who signed it, what happened to it   (2003-, 600 MB)
#   BILLS       the full text of every version of every measure          (2013-, ~7 GB)
#   FR          every document the Federal Register has published        (2000-, ~3 GB)
#   STATUTE     the Statutes at Large, every bound volume                (1789-, ~3 GB)
#   PLAW        the slip laws no bound volume has reached yet            (2013-)
#
# Resumable: BILLS, FR, STATUTE and PLAW each record their units in govinfo_units and skip
# what is there. BILLSTATUS has its own ledger and is rebuilt rather than resumed.
#
#   GOVINFO_ONLY="FR STATUTE"   load only these collections
#   GOVINFO_JOBS=4              downloads at a time
#   GOVINFO_LIMIT=3             a random few units, for a smoke test
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    shift
    govinfo_unit "$@"
    exit $?
fi

ensure_prereqs clickhouse curl unzip python3
create_tables

# PLAW last and STATUTE before it: PLAW only loads the laws the bound volumes have not
# reached, and it works that out by reading what STATUTE put in the table.
#
# BILLSTATUS is rebuilt rather than loaded. govinfo_load skips the congresses the ledger has
# and appends the sitting one, which is right on an empty table and wrong on a full one: run
# twice it puts the current congress in twice, and it did - 19,835 duplicate bills.
for collection in ${GOVINFO_ONLY:-BILLSTATUS BILLS FR STATUTE PLAW}; do
    case "$collection" in
        BILLSTATUS) govinfo_rebuild ;;
        *)          govinfo_backfill "$collection" ;;
    esac
done

log "done: $(table_rows govinfo_bills) bills, $(table_rows govinfo_bill_text) bill texts,"
log "      $(table_rows govinfo_fr_documents) Federal Register documents, $(table_rows govinfo_statutes) enacted laws"
