#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
# disk: 8G
# Loads the newest GM-SEUS release: a 1.8 GB zip that Zenodo serves in about 20 minutes, then a few
# minutes of loading. Does nothing if that release is already loaded; GMSEUS_FORCE=1 loads it again.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget unzip
create_tables
gmseus_run
