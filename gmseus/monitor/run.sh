#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows gmseus_projects 18000
assert_min_rows gmseus_arrays 30000
assert_min_rows gmseus_panel_rows 5000000
assert_min_rows gmseus_inverters 10000
assert_min_rows gmseus_naip_arrays 10000
assert_min_rows gmseus_naip_panel_rows 3000000
assert_min_rows gmseus_exclusions 6000

assert_unique gmseus_projects project_id
assert_unique gmseus_arrays array_id
assert_unique gmseus_panel_rows panel_id
assert_unique gmseus_naip_panel_rows panel_id

# All tables are replaced together, so they must come from one release and fit each other.
assert_query "one release in every table" "
    SELECT uniqExact(version) = 1 FROM (
        SELECT DISTINCT version FROM \`$DB\`.gmseus_projects UNION ALL SELECT DISTINCT version FROM \`$DB\`.gmseus_arrays
        UNION ALL SELECT DISTINCT version FROM \`$DB\`.gmseus_panel_rows UNION ALL SELECT DISTINCT version FROM \`$DB\`.gmseus_inverters
        UNION ALL SELECT DISTINCT version FROM \`$DB\`.gmseus_naip_arrays UNION ALL SELECT DISTINCT version FROM \`$DB\`.gmseus_naip_panel_rows
        UNION ALL SELECT DISTINCT version FROM \`$DB\`.gmseus_exclusions)"
assert_query "every array belongs to a project" "
    SELECT count() = 0 FROM \`$DB\`.gmseus_arrays WHERE project_id NOT IN (SELECT project_id FROM \`$DB\`.gmseus_projects)"
assert_query "every panel row belongs to an array" "
    SELECT count() = 0 FROM \`$DB\`.gmseus_panel_rows WHERE array_id NOT IN (SELECT array_id FROM \`$DB\`.gmseus_arrays)"
assert_query "every inverter belongs to a project" "
    SELECT count() = 0 FROM \`$DB\`.gmseus_inverters WHERE project_id NOT IN (SELECT project_id FROM \`$DB\`.gmseus_projects)"
assert_query "the arrays of a project add up to its capacity" "
    SELECT abs((SELECT sum(capacity_mw_dc) FROM \`$DB\`.gmseus_arrays) / (SELECT sum(capacity_mw_dc) FROM \`$DB\`.gmseus_projects) - 1) < 0.01"

# The coordinates are computed by the loader, from a projection in metres. The published centroid is
# independent of that computation, and so is the published area.
assert_query "the converted outlines contain the published centroid's neighbourhood" "
    SELECT countIf(longitude < x0 - 0.001 OR longitude > x1 + 0.001 OR latitude < y0 - 0.001 OR latitude > y1 + 0.001) = 0
    FROM (SELECT longitude, latitude, arrayFlatten(arrayMap(p -> p[1], geometry)) AS o,
                 arrayMin(p -> p.1, o) AS x0, arrayMax(p -> p.1, o) AS x1, arrayMin(p -> p.2, o) AS y0, arrayMax(p -> p.2, o) AS y1
          FROM \`$DB\`.gmseus_arrays)"
assert_query "the converted outlines have the published area" "
    SELECT countIf(abs(areaSpherical(geometry) * pow(6371008.8, 2) / array_area_m2 - 1) > 0.05) / count() < 0.001
    FROM \`$DB\`.gmseus_arrays WHERE array_area_m2 > 1000"
assert_query "every panel row is in the contiguous United States" "
    SELECT countIf(NOT (longitude BETWEEN -125 AND -66 AND latitude BETWEEN 24 AND 50)) = 0 FROM \`$DB\`.gmseus_panel_rows"

# -9999 is the source's missing value. One that got through would ruin every average.
assert_query "no -9999 in the measurements" "
    SELECT (SELECT countIf(least(capacity_mw_dc, capacity_mw_ac, ifNull(tilt_deg, 0), ifNull(row_spacing_m, 0), ifNull(row_width_m, 0),
                                 ifNull(storage_mw, 0), ifNull(initial_efficiency, 0)) < 0) FROM \`$DB\`.gmseus_projects) = 0
       AND (SELECT countIf(least(area_m2, width_m, length_m, ifNull(spacing_m, 0)) < 0) FROM \`$DB\`.gmseus_panel_rows) = 0"
assert_query "every project has a state" "
    SELECT countIf(state = '') = 0 FROM \`$DB\`.gmseus_projects"
assert_query "California has the most projects or the second most" "
    SELECT has((SELECT groupArray(state) FROM (SELECT state FROM \`$DB\`.gmseus_projects GROUP BY state ORDER BY count() DESC LIMIT 2)), 'CA')"
assert_query "both kinds of exclusion are present" "
    SELECT uniqExact(kind) = 2 FROM \`$DB\`.gmseus_exclusions"

monitor_finish
