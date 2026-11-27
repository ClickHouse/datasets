#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 10 * * *
# timeout: 12h
# NCBI rewrites the run metadata Parquet around 04:00 UTC; this asks mid-morning and reloads when
# it has changed. The 33 GB accession list is reloaded weekly - see sra_accessions_due.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables

sra_load_runs
if sra_accessions_due; then
    sra_load_accessions
else
    log "sra_accessions: loaded within the last ${SRA_ACCESSIONS_DAYS:-6} days"
fi
