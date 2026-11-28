#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
# Everything: the frozen CDBS bundle (177 MB, sixteen tables, 6.3 million rows, about 100 MiB stored, minutes) and
# then the live station directory (about 19,000 requests at four a second at most, a bit under
# an hour and a half). Re-running is cheap: a CDBS table already in the ledger is skipped, and so
# is a directory already harvested today.
#
#   FCC_FORCE=1                      reload what the ledgers say is already loaded
#   CDBS_TABLES="facility ..."       only these CDBS tables       (smoke tests only)
#   FCC_CDBS_ZIP=<path>              a copy of the bundle on disk  (smoke tests only)
#   FCC_PF_LIMIT=<n>                 the first n stations per list (smoke tests only)
#   FCC_SKIP_CDBS=1, FCC_SKIP_PF=1   one half only
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget unzip python3
create_tables
[ "${FCC_SKIP_CDBS:-0}" = 1 ] || cdbs_load
[ "${FCC_SKIP_PF:-0}" = 1 ] || pf_load
log "done: $(table_rows fcc_broadcast_cdbs_facility) CDBS facilities, $(table_rows fcc_broadcast_facilities) stations in the live directory"
