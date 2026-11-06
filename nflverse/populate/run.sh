#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 4h
# Every season from 1999 to whatever nflverse has published: 467 MB of Parquet, 1.2 M plays.
# A season already loaded is skipped, so this is safe to re-run and is also how the update works.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables
y="$NFLVERSE_FIRST"
until [ "$y" -gt "$(( $(date -u +%Y) + 1 ))" ]; do
    if [ "$(ch_query "SELECT count() FROM \`$DB\`.nflverse_plays WHERE season = $y")" -gt 0 ] \
       && [ "$y" -lt "$(date -u +%Y)" ]; then
        y=$((y + 1)); continue          # a finished season already loaded is never rewritten
    fi
    nflverse_season "$y" || { log "$y is not published yet; stopping"; break; }
    y=$((y + 1))
done
log "done: $(table_rows nflverse_plays) plays over $(ch_query "SELECT uniqExact(season) FROM \`$DB\`.nflverse_plays") seasons"
