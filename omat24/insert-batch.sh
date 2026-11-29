#!/usr/bin/env bash
# Called by stream.py for each finished batch: insert-batch.sh <batch.tsv> <rows> <files> <seq>.
# Runs in the environment of the populate unit that started the stream (DATASET, WORK_DIR,
# OMAT24_SPLIT, OMAT24_SUBSET, DATASETS_CONFIG are inherited).
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
load_config
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
omat24_insert_batch "$@"
