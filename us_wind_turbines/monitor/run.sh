#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows us_wind_turbines 60000

assert_query "a turbine appears once" "
    SELECT count() = uniqExact(case_id) FROM \`$DB\`.us_wind_turbines"
assert_query "every turbine has an id" "
    SELECT countIf(case_id = 0) = 0 FROM \`$DB\`.us_wind_turbines"

# Coordinates. These are the point of the dataset - the turbine itself, not a project centroid -
# so they must all exist and all be in the United States and its waters.
assert_query "every turbine has coordinates" "
    SELECT countIf(latitude = 0 AND longitude = 0) = 0 FROM \`$DB\`.us_wind_turbines"
# US territory includes the western Pacific, which is on the other side of the antimeridian:
# there is one turbine in Guam at 144.72 degrees EAST. A bounding box of negative longitudes
# covers the continental US, Alaska, Hawaii and Puerto Rico and silently excludes it.
assert_query "every turbine is in US territory" "
    SELECT countIf(latitude < 13 OR latitude > 72
                OR NOT ((longitude BETWEEN -180 AND -64) OR (longitude BETWEEN 144 AND 180))) = 0
    FROM \`$DB\`.us_wind_turbines"
assert_query "the lower 48 hold the great majority" "
    SELECT countIf(latitude BETWEEN 24 AND 50 AND longitude BETWEEN -126 AND -66) / count() > 0.9
    FROM \`$DB\`.us_wind_turbines"

# THE UNITS. turbine_capacity_kw is kilowatts and project_capacity_mw is megawatts, and the two
# being confused is the mistake this dataset invites. A modern turbine is 1,500-6,000 kW; if
# that column ever arrived in megawatts the numbers would be around 4 and this would catch it.
assert_query "turbine capacity is in kilowatts, not megawatts" "
    SELECT median(turbine_capacity_kw) BETWEEN 500 AND 10000
    FROM \`$DB\`.us_wind_turbines WHERE turbine_capacity_kw IS NOT NULL"
assert_query "project capacity is in megawatts, not kilowatts" "
    SELECT median(project_capacity_mw) BETWEEN 5 AND 1000
    FROM \`$DB\`.us_wind_turbines WHERE project_capacity_mw IS NOT NULL"
# And the two must agree with each other: a project's turbines, summed in kW, should be close to
# the project capacity in MW. This is the check that catches either column changing scale.
assert_query "a project's turbines add up to its stated capacity" "
    SELECT countIf(abs(kw_sum / 1000 - mw) / mw > 0.25) / count() < 0.15 FROM (
        SELECT project_name, state, sum(turbine_capacity_kw) AS kw_sum, any(project_capacity_mw) AS mw
        FROM \`$DB\`.us_wind_turbines
        WHERE turbine_capacity_kw IS NOT NULL AND project_capacity_mw > 0
        GROUP BY project_name, state
        HAVING count() = any(project_turbines))"

# Physical plausibility. A hub height over 200 m or a rotor over 300 m would be a unit error
# rather than a turbine.
assert_query "hub heights are plausible" "
    SELECT max(hub_height_m) < 250 AND min(hub_height_m) > 5
    FROM \`$DB\`.us_wind_turbines WHERE hub_height_m IS NOT NULL"
assert_query "rotor diameters are plausible" "
    SELECT max(rotor_diameter_m) < 300 AND min(rotor_diameter_m) > 5
    FROM \`$DB\`.us_wind_turbines WHERE rotor_diameter_m IS NOT NULL"
assert_query "total height exceeds hub height" "
    SELECT countIf(total_height_m <= hub_height_m) = 0 FROM \`$DB\`.us_wind_turbines
    WHERE total_height_m IS NOT NULL AND hub_height_m IS NOT NULL"
assert_query "project years run from the 1980s to next year" "
    SELECT min(project_year) >= 1980 AND max(project_year) <= toYear(now()) + 1
    FROM \`$DB\`.us_wind_turbines WHERE project_year > 0"

# The missing specifications are a known and bounded part of this source: a turbine confirmed
# from imagery but never matched to a model. All of them missing would mean the columns stopped
# parsing; none missing would mean empties were being read as zero.
assert_query "between 1% and 20% of turbines have no stated capacity" "
    SELECT countIf(turbine_capacity_kw IS NULL) / count() BETWEEN 0.01 AND 0.2
    FROM \`$DB\`.us_wind_turbines"
assert_query "confidence flags are 1 to 3" "
    SELECT countIf(attribute_confidence NOT IN (1,2,3)) = 0
       AND countIf(location_confidence NOT IN (1,2,3)) = 0 FROM \`$DB\`.us_wind_turbines"

# Anchors against the world. Texas has by far the most wind capacity of any state, and the
# turbines have grown steadily - a recent one is several times a 1990s one.
assert_query "Texas has the most turbines of any state" "
    SELECT (SELECT state FROM \`$DB\`.us_wind_turbines GROUP BY state ORDER BY count() DESC LIMIT 1) = 'TX'"
assert_query "turbines got bigger" "
    SELECT (SELECT avg(turbine_capacity_kw) FROM \`$DB\`.us_wind_turbines WHERE project_year >= 2020)
         > (SELECT avg(turbine_capacity_kw) FROM \`$DB\`.us_wind_turbines WHERE project_year BETWEEN 1990 AND 2000) * 2"
assert_query "the named manufacturers include the big three" "
    SELECT countIf(manufacturer IN ('GE Wind', 'Vestas', 'Siemens Gamesa Renewable Energy')) > 0
    FROM \`$DB\`.us_wind_turbines"

monitor_finish
