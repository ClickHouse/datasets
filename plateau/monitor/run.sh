#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# 303 datasets and 29,290,201 buildings in FLATEAU v2 (2026-11-28). PLATEAU only grows, so these
# are floors; the exact counts are held to the manifest below.
assert_min_rows plateau_datasets 303
assert_min_rows plateau_buildings 29000000

# Every table against the manifest's own row counts. The loader checks the same thing before it
# swaps, so a failure here means a table was changed afterwards, or swapped from a different load.
assert_query "plateau_buildings holds every building the manifest lists" "
    SELECT (SELECT count() FROM \`$DB\`.plateau_buildings) = (SELECT sum(buildings) FROM \`$DB\`.plateau_datasets)"
assert_query "plateau_building_data_quality has a row per building" "
    SELECT (SELECT count() FROM \`$DB\`.plateau_building_data_quality) = (SELECT sum(buildings) FROM \`$DB\`.plateau_datasets)"
assert_query "plateau_building_details matches the manifest" "
    SELECT (SELECT count() FROM \`$DB\`.plateau_building_details) = (SELECT sum(detail_rows) FROM \`$DB\`.plateau_datasets)"
assert_query "plateau_large_customer_facilities matches the manifest" "
    SELECT (SELECT count() FROM \`$DB\`.plateau_large_customer_facilities) = (SELECT sum(large_customer_facility_rows) FROM \`$DB\`.plateau_datasets)"
assert_query "plateau_building_risks matches the manifest" "
    SELECT (SELECT count() FROM \`$DB\`.plateau_building_risks) = (SELECT sum(risk_rows) FROM \`$DB\`.plateau_datasets)"
assert_query "every dataset has buildings, and every building a dataset" "
    SELECT (SELECT uniqExact(dataset_id) FROM \`$DB\`.plateau_buildings) = (SELECT count() FROM \`$DB\`.plateau_datasets)
       AND (SELECT count() FROM \`$DB\`.plateau_buildings
            WHERE dataset_id NOT IN (SELECT dataset_id FROM \`$DB\`.plateau_datasets)) = 0"

# gml_id is the join key of every table, and it is the column a join in the loader once renamed
# to s.gml_id - which the insert then dropped, leaving it empty. Unique within a dataset.
assert_query "every building has a gml_id" "
    SELECT countIf(gml_id = '') = 0 FROM \`$DB\`.plateau_buildings"
assert_unique plateau_buildings "dataset_id, gml_id"
# Across datasets a gml_id repeats where a border tile is delivered to both municipalities:
# 1,709,386 extra rows, 5.8%, in 2026-11-28's load, almost all between Tokyo's wards and cities.
# A share far above that is a dataset loaded twice, not a border.
assert_query "border duplicates are the border's, not a double load" "
    SELECT 1 - uniqExact(gml_id) / count() BETWEEN 0.02 AND 0.10 FROM \`$DB\`.plateau_buildings"
assert_unique plateau_large_customer_facilities "dataset_id, gml_id"
assert_query "every detail row joins a building" "
    SELECT count() = 0 FROM \`$DB\`.plateau_building_details
    WHERE (dataset_id, gml_id) NOT IN (SELECT dataset_id, gml_id FROM \`$DB\`.plateau_buildings)"

# Japan runs from Okinotorishima at 20 N to Hokkaido at 45 N, and from Yonaguni at 122 E to
# Minamitorishima at 154 E. The source is JGD2011 longitude/latitude, so this also catches a
# reprojection to plane-rectangular metres.
assert_query "every building is in Japan" "
    SELECT countIf(lat < 20 OR lat > 46 OR lon < 122 OR lon > 154) = 0 FROM \`$DB\`.plateau_buildings"
assert_query "the centroid lies in the footprint's bounding box" "
    SELECT countIf(NOT (lon BETWEEN cal_xmin - 1e-6 AND cal_xmax + 1e-6 AND lat BETWEEN cal_ymin - 1e-6 AND cal_ymax + 1e-6)) / count() < 0.0001
    FROM \`$DB\`.plateau_buildings"
assert_query "every footprint has a closed outer ring" "
    SELECT countIf(length(footprint) = 0 OR length(footprint[1][1]) < 4) = 0 FROM \`$DB\`.plateau_buildings"
# 426 buildings in five cities are several pieces under one id - the reason the column is a
# MultiPolygon and the geometry is decoded from WKB at all.
assert_query "the multipolygons survived the decode" "
    SELECT countIf(length(footprint) > 1) BETWEEN 300 AND 1000 FROM \`$DB\`.plateau_buildings"
assert_query "footprint areas are plausible" "
    SELECT median(cal_area_m2) BETWEEN 30 AND 300 AND countIf(cal_area_m2 > 1000000) = 0 FROM \`$DB\`.plateau_buildings"

# Heights. The highest measured_height is Tokyo Skytree's, 355.5 m - the survey's figure, not the
# tower's 634 m - and the tallest buildings proper are 300-330 m.
assert_query "measured heights are plausible" "
    SELECT countIf(measured_height < 0 OR measured_height > 400) / count() < 0.0001
    FROM \`$DB\`.plateau_buildings WHERE measured_height IS NOT NULL"

# The source's 0001-01-01 placeholder is NULL here, not clamped to 1900-01-01.
assert_query "no creation date is clamped to 1900" "
    SELECT countIf(creation_date = '1900-01-01') = 0 FROM \`$DB\`.plateau_buildings"

assert_query "all six hazards are loaded" "
    SELECT arraySort(groupUniqArray(hazard)) = ['flooding', 'high_tide', 'inland_flooding', 'land_slide', 'reservoir_flooding', 'tsunami']
    FROM \`$DB\`.plateau_building_risks"
# land_slide's description_code is a number in the source and text elsewhere; a NULL number cast
# naively to text is '0', which is not a code PLATEAU uses.
assert_query "land_slide codes were converted, not zero-filled" "
    SELECT countIf(description_code = '0') = 0 FROM \`$DB\`.plateau_building_risks WHERE hazard = 'land_slide'"

monitor_finish
