#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows mylnikov_wifi 25000000
assert_min_rows mylnikov_cells 25000000
assert_query "every BSSID is twelve hex digits" "
    SELECT countIf(NOT match(bssid, '^[0-9A-F]{12}\$')) = 0 FROM \`$DB\`.mylnikov_wifi"
# Not unique: the dump is a compilation, so an access point carries one row per upstream source that
# saw it - one, two or three, never more. A load that started duplicating everything would break this.
assert_query "no BSSID appears more than three times" "
    SELECT max(n) <= 3 FROM (SELECT count() AS n FROM \`$DB\`.mylnikov_wifi GROUP BY bssid)"
assert_query "an access point's rows agree on where it is" "
    SELECT quantile(0.9)(spread) < 100 FROM (
        SELECT greatCircleDistance(min(lon), min(lat), max(lon), max(lat)) AS spread
        FROM \`$DB\`.mylnikov_wifi GROUP BY bssid HAVING count() > 1 LIMIT 500000)"
assert_query "coordinates are on Earth and not at Null Island" "
    SELECT countIf(lat NOT BETWEEN -90 AND 90 OR lon NOT BETWEEN -180 AND 180
                   OR (lat = 0 AND lon = 0)) = 0
    FROM \`$DB\`.mylnikov_wifi"
assert_query "cells carry a country and a network" "
    SELECT countIf(mcc = 0 OR mcc > 999) / count() < 0.01 FROM \`$DB\`.mylnikov_cells"
assert_query "the radio types are the ones the world uses" "
    SELECT countIf(radio_type NOT IN ('GSM', 'UMTS', 'WCDM', 'LTE', 'CDMA', '')) / count() < 0.01
    FROM \`$DB\`.mylnikov_cells"
# Same compilation effect as the Wi-Fi table: a cell carries one row per upstream source, once or
# twice, never more.
assert_query "no cell appears more than twice" "
    SELECT max(n) <= 2 FROM (
        SELECT count() AS n FROM \`$DB\`.mylnikov_cells GROUP BY mcc, mnc, lac, cellid)"
# Looser than the Wi-Fi equivalent on purpose: a cell's position is the centroid of its coverage, not a
# tower, so two sources triangulating the same cell land a few hundred metres apart as a matter of
# course.
assert_query "a cell's rows agree to within a few kilometres" "
    SELECT quantile(0.9)(spread) < 10000 FROM (
        SELECT greatCircleDistance(min(lon), min(lat), max(lon), max(lat)) AS spread
        FROM \`$DB\`.mylnikov_cells GROUP BY mcc, mnc, lac, cellid HAVING count() > 1 LIMIT 300000)"
assert_query "timestamps sit inside the project's lifetime" "
    SELECT countIf(updated < '2010-01-01' OR updated > '2020-06-01') / count() < 0.01
    FROM \`$DB\`.mylnikov_cells"
monitor_finish
