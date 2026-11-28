#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 2h
# The whole 2021 release: 417 MB down, two tables. It is the only release AO3 has made, so there
# is no update script; run this again only to rebuild.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip
create_tables
ao3_run
