#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 2 * * 1
# timeout: 24h
# Weekly, although Wikimedia remakes the dump every two or three days. A reload is 100 GB off a
# mirror and four hours of JSON parsing for a dataset whose answers do not move much in a week;
# taking every dump would be three times the work for a day and a half of freshness.
#
# Every table is replaced. There is no append: the dump is a snapshot of the whole wikibase, and
# an entity that was deleted or merged overnight has to leave here too. A run that dies partway
# resumes at the chunk it reached.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl lbzip2 python3
create_tables

wikidata_run

log "done: $(table_rows wikidata_entities) entities, $(table_rows wikidata_claims) statements"
