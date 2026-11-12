#!/usr/bin/env bash
# runner: machine
# cpu: 32
# memory: 32G
# disk: 100G
# mode: once
# timeout: 12h
# Parses the six periodic-orbit catalogues, integrates every orbit over exactly one period, and
# loads both the catalogue and the 455 million points of trajectory.
#
#   TB_JOBS=16     parallel integrator shards
#   TB_RTOL=1e-12  relative tolerance of the step controller
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse git gcc python3
create_tables

REV="$(tb_checkout)"
log "sjtu-liao/three-body at $REV"
tb_build
tb_catalogue

tb_trajectories
log "three_body_trajectories: $(table_rows three_body_trajectories) rows"

tb_orbits
log "three_body_orbits: $(table_rows three_body_orbits) rows"

tb_pictures
log "three_body_pictures: $(table_rows three_body_pictures) rows"

# The ledger is derived from what was actually loaded rather than from a list in this script, so
# a family that silently parsed to nothing cannot be reported as present.
ch_query "INSERT INTO \`$DB\`.three_body_files (family, source_file, orbits, revision)
          SELECT family, any(source_file), count(), '$REV'
          FROM \`$DB\`.three_body_orbits GROUP BY family"

log "done: $(table_rows three_body_orbits) orbits, $(table_rows three_body_trajectories) points"
