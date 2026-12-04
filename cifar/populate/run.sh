#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 2h
# Loads CIFAR-10 and CIFAR-100 - 60,000 labelled 32x32 colour images each, the pixels in the row -
# from the binary tarballs at the University of Toronto. Each table is replaced whole.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3
create_tables

cifar_load 10
cifar_load 100
log "done: $(table_rows cifar10) + $(table_rows cifar100) images"
