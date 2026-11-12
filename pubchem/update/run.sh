#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 15 5 * * 3
# timeout: 24h
# Weekly, and a full reload.
#
# PubChem rebuilds these files nightly, and a rebuild restates everything: a structure gets a
# better title, a depositor withdraws a substance, an assay is re-curated. There is nothing to
# append. `fetch` compares the Content-Length before downloading, so the files that did not
# change are not fetched again - which is most of the 2,015 bioactivity archives.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
pubchem_run
