#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 8h
# disk: 10G
# Loads both TinyStories corpora: V1 with its generation prompts, and the GPT-4-only V2.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3 wget
create_tables
cd "$WORK_DIR"
# Each corpus is skipped if it is already in. Two independent downloads of 1.5 and 2.1 GB, and
# a failure in the second should not mean fetching the first again - which is exactly what
# happened the first time this ran, when the V2 validation file turned out to be called
# `-valid.txt` and not `-validation.txt`.
if [ "$(table_rows tinystories)" = 0 ]; then ts_load_all; else log "tinystories: already loaded, skipping"; fi
if [ "$(table_rows tinystories_v2)" = 0 ]; then ts_load_v2; else log "tinystories_v2: already loaded, skipping"; fi
log "done: $(printf "%'d" "$(table_rows tinystories)") V1 and $(printf "%'d" "$(table_rows tinystories_v2)") V2 stories"
