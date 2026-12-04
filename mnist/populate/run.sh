#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 2h
# Loads the MNIST family - MNIST, QMNIST, xnist, Fashion-MNIST, Kuzushiji-MNIST, Kuzushiji-49,
# Kuzushiji-Kanji and EMNIST - as raw pixels, one table at a time, each rebuilt whole.
#
#   MNIST_TABLES="mnist emnist"   only these tables
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables

mnist_fetch
mnist_pylib
for t in $MNIST_TABLES; do
    mnist_load "$t"
done
log "done"
