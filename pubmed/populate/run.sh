#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 96h
# disk: 60G
# The 2026 baseline and then every update file published since it was cut. Resumable: a file
# in pubmed_files is never fetched again, so a run that stops picks up where it left off.
#
#   PUBMED_JOBS=4   files in flight; do not raise it, NCBI serves the world from that host
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then pubmed_load_file "$2" "$3"; exit $?; fi

ensure_prereqs clickhouse curl wget python3
create_tables
cd "$WORK_DIR"
# Baseline first. The two directories share one numbering, so loading them the other way round
# would work, but the baseline is the bulk and finishing it first makes the table useful sooner.
pubmed_backfill baseline
pubmed_backfill updatefiles
log "done: $(printf "%'d" "$(table_rows pubmed)") citations, $(printf "%'d" "$(table_rows pubmed_references)") references"
