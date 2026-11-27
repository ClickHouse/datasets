#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

L="\`$DB\`.satellite_scenes_files"
S2="\`$DB\`.satellite_scenes_sentinel2_l2a"
LS="\`$DB\`.satellite_scenes_landsat_c2_l2"
GRD="\`$DB\`.satellite_scenes_sentinel1_grd"
RTC="\`$DB\`.satellite_scenes_sentinel1_rtc"

# Counts measured on 2026-11-27, less a margin. A collection only grows, so falling below these
# means rows were lost, not that the archive shrank.
assert_min_rows satellite_scenes_sentinel2_l2a 45000000
assert_min_rows satellite_scenes_landsat_c2_l2 10000000
assert_min_rows satellite_scenes_sentinel1_grd 3800000
assert_min_rows satellite_scenes_sentinel1_rtc 3000000
assert_fresh satellite_scenes_sentinel2_l2a datetime '14 DAY'
assert_fresh satellite_scenes_landsat_c2_l2 datetime '21 DAY'
assert_fresh satellite_scenes_sentinel1_grd datetime '14 DAY'
assert_fresh satellite_scenes_sentinel1_rtc datetime '21 DAY'

# The ledger is written from query_log and from the Parquet files' own metadata, the tables are
# counted directly: the three must agree, per collection. A superseded export whose rows were not
# removed, a file loaded twice, or an insert that wrote less than its file all show up here.
for pair in "sentinel-2-l2a $S2" "landsat-c2-l2 $LS" "sentinel-1-grd $GRD" "sentinel-1-rtc $RTC"; do
    set -- $pair
    assert_query "$1: the table holds exactly what the ledger says was loaded" "
        SELECT (SELECT count() FROM $2)
             = (SELECT sum(rows_loaded) FROM $L FINAL WHERE collection = '$1')
           AND (SELECT sum(rows_loaded) FROM $L FINAL WHERE collection = '$1')
             = (SELECT sum(file_rows) FROM $L FINAL WHERE collection = '$1')"
    assert_query "$1: every scene is in the table once" "
        SELECT count() = uniqExact(sipHash64(id)) FROM $2"
    assert_query "$1: every row came from a file in the ledger" "
        SELECT count() = 0 FROM (SELECT DISTINCT source_file FROM $2)
        WHERE source_file NOT IN (SELECT file FROM $L FINAL WHERE collection = '$1')"
    # Longitudes are checked loosely on purpose: near the antimeridian Sentinel-2, Landsat and RTC
    # footprints are unwrapped past +-180 (Landsat to just past +-540), and GRD wraps them and writes
    # west > east instead. Both are the source's; see the README.
    assert_query "$1: every scene has a footprint and a sane bbox" "
        SELECT countIf(empty(footprint)) = 0
           AND countIf(south < -90 OR north > 90 OR south > north OR west < -720 OR east > 720) = 0
        FROM $2"
    assert_query "$1: every scene has links to its files" "
        SELECT countIf(length(assets) = 0) = 0 FROM $2"
done

assert_query "one export file per month and collection" "
    SELECT count() = uniqExact((collection, period_start)) FROM $L FINAL"
# A new property in the source gets a column, not silence. See lib.sh.
assert_query "no export file carries a property the loader does not map" "
    SELECT countIf(notEmpty(unknown_columns)) = 0 FROM $L FINAL"

assert_query "Sentinel-2: the cloud classes are percentages" "
    SELECT countIf(cloud_cover < 0 OR cloud_cover > 100 OR nodata_pixel_percentage < 0 OR nodata_pixel_percentage > 100) = 0
    FROM $S2"
assert_query "Sentinel-2: tiles are MGRS 100 km squares" "
    SELECT countIf(NOT match(mgrs_tile, '^[0-9]{2}[C-X][A-Z]{2}\$')) = 0 FROM $S2"
assert_query "Landsat: path and row are on the WRS-2 grid" "
    SELECT countIf(wrs_path NOT BETWEEN 1 AND 233 OR wrs_row NOT BETWEEN 1 AND 248) = 0 FROM $LS"
# Except twelve stripmap slices of 2014-06-15, before Sentinel-1A reached its operational orbit:
# the catalog gives them relative orbit 5087.
assert_query "Sentinel-1: relative orbits are 1 to 175" "
    SELECT (SELECT countIf(relative_orbit NOT BETWEEN 1 AND 175 AND datetime >= '2014-07-01') FROM $GRD)
         + (SELECT countIf(relative_orbit NOT BETWEEN 1 AND 175) FROM $RTC) = 0"
monitor_finish
