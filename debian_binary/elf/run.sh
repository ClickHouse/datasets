#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# disk: 200G
# The ELF pass on its own: debian_binary_elf and its detail tables, rebuilt from what
# debian_binary_files holds now, without fetching anything. The weekly update runs the same pass
# after it has reloaded the files, so this is for the first build and for a parser change.
# Resumable, like the load: a run that dies keeps its staging tables and its pinned list.
#
# Takes the dataset's write lock, the one update takes: the pass reads debian_binary_files, and
# the update swaps it.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3 pip
create_tables

debian_binary_elf_run
