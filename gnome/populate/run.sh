#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 3h
# GNoME, whole: five objects (about 640 MB) from the public bucket, the CIFs parsed in Python,
# four tables staged and swapped in. About ten minutes.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

gnome_run "${GNOME_FORCE:-0}"
