#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# One dump, six tables, about four hours of JSON. The same code path as the weekly update, so
# this exists only to create the tables for the first run.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl lbzip2 python3
create_tables

wikidata_run

log "done: $(table_rows wikidata_entities) entities, $(table_rows wikidata_claims) statements,"
log "      $(table_rows wikidata_terms) terms, $(table_rows wikidata_references) reference snaks"
