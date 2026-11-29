#!/usr/bin/env bash
# Called by stream.py for each finished batch: insert-batch.sh <batch.tsv> <frames> <members> <seq>.
# Runs in the environment of the populate unit that started the stream (DATASET, WORK_DIR,
# OC_PROJECT, OC_SOURCE, OC_SPLIT, DATASETS_CONFIG are inherited).
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
load_config
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
oc_insert_batch "$@"
