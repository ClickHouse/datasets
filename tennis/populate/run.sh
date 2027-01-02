#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 2h
# The whole database, rebuilt from the current files. 118 MB, a few minutes.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables
rm -f "$WORK_DIR/files.json"    # the listing is cached for one run, not for ever
tml_load_matches tennis_matches
tml_load_players tennis_players
tml_load_rankings tennis_rankings
log "done: $(table_rows tennis_matches) matches, $(table_rows tennis_players) players, $(table_rows tennis_rankings) ranking rows"
