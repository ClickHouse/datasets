#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 15 5 * * 1
# timeout: 24h
# Mondays: the tabular tables, each replaced only if what the API returns has changed (Macrostrat
# is edited continuously but slowly - new columns, unit revisions, newly ingested maps' sources).
# The map polygons are harvested again in full when the last harvest is more than 27 days old, so
# about monthly: thousands of requests is a reasonable load once a month and not once a week.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables
macro_load_tables
if [ "$(ch_query "SELECT count() FROM \`$DB\`.macrostrat_loads FINAL
                  WHERE table_name = 'macrostrat_map_polygons' AND sha256 LIKE '%-0-0' AND loaded_at > now() - INTERVAL 27 DAY")" = 0 ]; then
    macro_load_polygons
else
    log "map polygons: harvested within the last 27 days; not this week"
fi
