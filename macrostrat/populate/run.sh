#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# Everything: the tabular API (columns, units, sections, names, intervals, minerals, references,
# map sources, drilling sites, fossils, measurements, dictionaries - a few hundred requests and
# about 1 GB of JSON, under an hour) and then the geologic map polygons, harvested a thousand
# map_ids at a time (about 4,600 requests one at a time, tens of GB of GeoJSON - expect several
# hours; it resumes where it stopped within the same month).
#
#   MACRO_TABLES="units minerals"        only these tabular tables, no prefix (smoke tests only)
#   MACRO_MEASUREMENT_IDS="2 3"          only these measurement types (smoke tests only)
#   MACRO_MAP_ID_FROM / MACRO_MAP_ID_TO  only this map_id range (smoke tests only)
#   MACRO_SKIP_TABLES=1, MACRO_SKIP_POLYGONS=1   one half only
#   MACRO_FORCE=1                        reload tables whose content is unchanged
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables
[ "${MACRO_SKIP_TABLES:-0}" = 1 ] || macro_load_tables
[ "${MACRO_SKIP_POLYGONS:-0}" = 1 ] || macro_load_polygons
log "done: $(table_rows macrostrat_units) units, $(table_rows macrostrat_map_polygons) map polygons"
