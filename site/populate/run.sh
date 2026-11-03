#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 30m
# Reads the repository into the website's metadata tables. Cheap and idempotent: run it after any
# commit that changes a README, a query or site/tags.tsv.
#
# The static files are NOT loaded here. They are server-local, like the handlers that serve them,
# and site/install-handlers.sh puts them on the serving node - so a change to the stylesheet or
# the front end is a re-install rather than a republish of the whole database.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3
create_tables
site_refresh datasets site_datasets
site_refresh queries  site_queries
site_refresh tables   site_tables
# FINAL, because a refresh supersedes rows rather than deleting them: the raw count includes
# every previous load until the parts merge.
site_count() { ch_query "SELECT count() FROM \`$DB\`.\`$1\` FINAL"; }
log "done: $(site_count site_datasets) datasets, $(site_count site_tables) tables, $(site_count site_queries) example queries"
