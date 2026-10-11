#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 5 * * *
# timeout: 6h
# Daily, a few hours after NCBI's own nightly rebuild. The assembly summaries are regenerated every
# day around 09:00 UTC and the prokaryote reports a little before that; 05:40 the following morning
# is comfortably after the slowest of them and well away from the hour everyone else picks.
#
# The work is identical to populate - the files are snapshots, so there is nothing incremental to
# do - which is why this is the same six calls rather than a separate path that could drift.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl tar gzip
create_tables
ncbi_load_taxonomy ncbi_taxonomy
ncbi_load_assemblies ncbi_assemblies
ncbi_load_checkm ncbi_checkm
ncbi_load_ani ncbi_ani
ncbi_load_fcs ncbi_fcs
ncbi_load_species_genome_size ncbi_species_genome_size
log "updated: $(table_rows ncbi_assemblies) assemblies, $(table_rows ncbi_taxonomy) taxa"
