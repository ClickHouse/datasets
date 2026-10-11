#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
# Eight static files, about 3.5 GB, fetched one at a time. Every table is replaced wholesale from a
# staging table rather than appended to: NCBI publishes the current state of the archive, not a
# changelog, and assemblies are suppressed as well as added.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl tar gzip
create_tables

# Taxonomy first: it is the smallest and the one every other table joins to, so a failure here is
# worth hitting before spending an hour on the rest.
ncbi_load_taxonomy ncbi_taxonomy
log "taxonomy: $(table_rows ncbi_taxonomy) taxa"

ncbi_load_assemblies ncbi_assemblies
log "assemblies: $(table_rows ncbi_assemblies)"

ncbi_load_checkm ncbi_checkm
log "checkm: $(table_rows ncbi_checkm)"

ncbi_load_ani ncbi_ani
log "ani: $(table_rows ncbi_ani)"

ncbi_load_fcs ncbi_fcs
log "fcs: $(table_rows ncbi_fcs)"

ncbi_load_species_genome_size ncbi_species_genome_size
log "species genome sizes: $(table_rows ncbi_species_genome_size)"

log "done"
