#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

TABLES="columns units sections strat_names strat_name_concepts intervals minerals refs map_sources drilling_sites fossils definitions measurements map_polygons"
LATEST="SELECT table_name, argMax(rows_loaded, loaded_at) AS rows_loaded, argMax(records, loaded_at) AS records, max(loaded_at) AS last_at
        FROM \`$DB\`.macrostrat_loads FINAL GROUP BY table_name"

################################################################################
# Every table, each holding exactly what its last load wrote
################################################################################

for t in $TABLES; do
    table_exists "macrostrat_$t" || { monitor_fail "table macrostrat_$t does not exist"; continue; }
    assert_query "macrostrat_$t holds exactly its last load" "
        SELECT (SELECT count() FROM \`$DB\`.macrostrat_$t) = rows_loaded AND rows_loaded = records AND rows_loaded > 0
        FROM ($LATEST) WHERE table_name = 'macrostrat_$t'"
done
# The tables are checked weekly whether or not they change, but the ledger only gets a row when
# one does, so freshness is the polygons' monthly harvest - the one load that always writes.
assert_query "the map polygons were harvested within the last 40 days" "
    SELECT last_at >= now() - INTERVAL 40 DAY FROM ($LATEST) WHERE table_name = 'macrostrat_map_polygons'"
assert_query "the last polygon load was a full walk of the map_id space" "
    SELECT argMax(sha256, loaded_at) LIKE '%-0-0' FROM \`$DB\`.macrostrat_loads FINAL WHERE table_name = 'macrostrat_map_polygons'"

################################################################################
# Against the source's own counts, now
################################################################################

# /stats gives the units and columns per project, as the database counts them.
stats="$(curl -fsS -A "$MACRO_UA" --max-time 120 "$MACRO_API/stats?all" 2>/dev/null \
         | python3 -I -c 'import json, sys
d = json.load(sys.stdin)["success"]["data"]
print(sum(p["units"] for p in d), sum(p["columns"] for p in d))' 2>/dev/null)" || stats=""
if [ -n "$stats" ]; then
    read -r units cols <<<"$stats"
    # /stats counts active units in active columns; the table also has in-process and obsolete
    # ones, so it must hold at least that many and not wildly more.
    assert_query "units cover every active unit /stats counts ($units)" "
        SELECT count() >= $units * 0.99 AND count() <= $units * 1.1 FROM \`$DB\`.macrostrat_units"
    # Its column count (3,878 on 2026-11-29) is every status, the same as the table's.
    assert_query "columns cover every column /stats counts ($cols)" "
        SELECT count() >= $cols * 0.99 FROM \`$DB\`.macrostrat_columns"
else
    monitor_fail "could not read /stats to compare against"
fi
# The map: every source with features should have polygons, and the total should not fall short
# of the sources' own feature counts (which lag behind the polygons; see lib.sh).
assert_query "the map polygons are at least 90% of the sources' feature counts" "
    SELECT (SELECT count() FROM \`$DB\`.macrostrat_map_polygons) >= 0.9 * sum(features) FROM \`$DB\`.macrostrat_map_sources"
assert_query "at least 95% of the map sources with features have polygons" "
    SELECT countIf(source_id IN (SELECT DISTINCT source_id FROM \`$DB\`.macrostrat_map_polygons)) >= 0.95 * count()
    FROM \`$DB\`.macrostrat_map_sources WHERE features > 0"
assert_query "every measurement type in the dictionary was asked for" "
    SELECT (SELECT uniqExact(measurement_id) FROM \`$DB\`.macrostrat_measurements)
         >= (SELECT countIf(JSONExtractUInt(doc, 't_units') > 0) FROM \`$DB\`.macrostrat_definitions WHERE kind = 'measurements')"

################################################################################
# Shape: the DEFAULT expressions over doc, and the geometry
################################################################################

assert_unique macrostrat_units unit_id
assert_unique macrostrat_columns col_id
assert_unique macrostrat_strat_names strat_name_id
assert_unique macrostrat_map_polygons map_id
assert_query "unit ids, column ids and ages were parsed out of doc" "
    SELECT countIf(unit_id = 0 OR col_id = 0) = 0 AND countIf(b_age IS NOT NULL) / count() > 0.9 FROM \`$DB\`.macrostrat_units"
assert_query "unit ages run the right way round" "
    SELECT countIf(t_age > b_age) / count() < 0.001 FROM \`$DB\`.macrostrat_units WHERE t_age IS NOT NULL AND b_age IS NOT NULL"
assert_query "nearly every unit's column is in macrostrat_columns" "
    SELECT countIf(col_id NOT IN (SELECT col_id FROM \`$DB\`.macrostrat_columns)) / count() < 0.01 FROM \`$DB\`.macrostrat_units"
# Active and obsolete columns all have a polygon; most in-process ones are still a point.
assert_query "column polygons are present and on Earth" "
    SELECT countIf(empty(geom) AND status_code = 'active') = 0
       AND countIf(arrayExists(p -> arrayExists(r -> arrayExists(c -> abs(c.1) > 180 OR abs(c.2) > 90, r), p), geom)) = 0
    FROM \`$DB\`.macrostrat_columns"
# Macrostrat itself serves a few polygons with `"coordinates": []` - twelve on 2026-11-29, in
# sources 177, 187 and 249 (map_id 3282796 is one) - and they are kept as served. A parse that
# dropped geometries would empty far more than one in a hundred thousand.
assert_query "map polygons all have a source, and all but a handful a geometry" "
    SELECT countIf(empty(geom)) / count() < 0.00001 AND countIf(source_id = 0) = 0 FROM \`$DB\`.macrostrat_map_polygons"
assert_query "map polygons' sources are in macrostrat_map_sources" "
    SELECT countIf(source_id NOT IN (SELECT source_id FROM \`$DB\`.macrostrat_map_sources)) / count() < 0.02
    FROM \`$DB\`.macrostrat_map_polygons"
assert_query "all four map scales are present" "
    SELECT arraySort(groupUniqArray(scale)) = ['large', 'medium', 'small', 'tiny'] FROM \`$DB\`.macrostrat_map_polygons"
assert_query "the Phanerozoic starts where it should" "
    SELECT b_age BETWEEN 538 AND 542 FROM \`$DB\`.macrostrat_intervals WHERE name = 'Phanerozoic'"
monitor_finish
