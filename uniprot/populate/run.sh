#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# The first load of the current release. The same code path as the update; about 220 GB of gzip
# streamed from ftp.uniprot.org through the parsers, nothing stored locally.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl pigz
create_tables

up_relnotes
up_load_proteins
up_load_idmapping
up_load_uniref
