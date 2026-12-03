#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 2h
# Loads the whole AMCSD (cif.zip, ~21,700 CIF files) into amcsd_structures. A few minutes: one
# 65 MB download, a minute of parsing. See lib.sh for why the file may come from the Internet
# Archive rather than rruff.net.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
create_tables

amcsd_run
