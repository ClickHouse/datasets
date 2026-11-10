#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 8h
# One dump, fourteen tables. The same work the daily update does, so this exists only to be the
# first run: it creates the tables and then hands over to the same code path.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl zstd python3
create_tables

repology_run

log "done: $(table_rows repology_packages) packages in $(table_rows repology_repositories) repositories,"
log "      $(table_rows repology_projects) projects, $(table_rows repology_maintainers) maintainers,"
log "      $(table_rows repology_project_releases) releases, $(table_rows repology_links) links"
