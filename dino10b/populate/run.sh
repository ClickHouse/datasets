#!/usr/bin/env bash
# runner: machine
# cpu: 16
# memory: 64G
# disk: 500G
# mode: once
# timeout: 480h
# Ten billion DINOv2 descriptors, 10.3 TB, fifty chunks of 200 GB. Days of transfer; resumable
# at the file, because the ledger records each one as it lands.
#
#   DINO_CHUNKS=50     how many base chunks (1 chunk = 200 M vectors)
#   DINO_CONN=16       aria2c connections per file
#   DINO_SKIP_BASE=1   only the small parts: queries, ground truth, training split
#
# Order is deliberate: the small tables first, so that the dataset is usable - and the ground
# truth checkable against brute force over the first million vectors - long before the tenth
# terabyte arrives.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse gcc aria2 python3
pip_install numpy
create_tables
dino_build

dino_load_bvecs "queries_clean.bvecs" dino10b_queries 0 32
log "dino10b_queries: $(table_rows dino10b_queries) vectors"

# Guarded, unlike the .bvecs files: the ground truth is sixteen small files loaded through one
# staging swap rather than one ledger row each, so a resumed run would otherwise re-download
# and re-insert all of it before getting back to the terabytes.
if [ "$(table_rows dino10b_ground_truth)" != 16000000 ]; then
    dino_ground_truth
fi
log "dino10b_ground_truth: $(table_rows dino10b_ground_truth) rows"

dino_load_bvecs "train_queries_99M.bvecs" dino10b_train 0 32
log "dino10b_train: $(table_rows dino10b_train) vectors"

if [ "${DINO_SKIP_BASE:-0}" != 1 ]; then
    for i in $(seq 0 $((DINO_CHUNKS - 1))); do
        dino_load_bvecs "$(printf 'chunked_base_10B/chunk_%04d.bvecs' "$i")" \
                        dino10b_vectors $((i * DINO_PER_CHUNK)) 64
        log "$((i + 1)) of $DINO_CHUNKS chunks, $(table_rows dino10b_vectors) vectors"
    done
fi
log "done: $(table_rows dino10b_vectors) base vectors"
