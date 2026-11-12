#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# The whole of PubChem: about 34 GB of compressed source, 120 million compounds, 300 million
# substance records and the measurements of 1.7 million assays.
#
# Idempotent. Every table is replaced whole and the downloads are cached in $STATE_DIR/files
# keyed on size, so a second run re-reads rather than re-fetches.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
pubchem_run
