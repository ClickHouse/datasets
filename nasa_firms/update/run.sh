#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 11 * * 0
# timeout: 12h
# The country archive of the current year grows through the year: reload it weekly.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
create_tables
# Both the current year and the one before it, every week, not just in January. The country
# archive for a year appears some time after that year ends and is revised afterwards, so
# "last year" is the one that actually changes; firms_load_year returns straight away for a
# year the source has not published.
y="$(date -u +%Y)"
firms_load_year $(( y - 1 ))
firms_load_year "$y"
