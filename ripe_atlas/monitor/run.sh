#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows atlas_probes 10000000
assert_min_rows atlas_measurements 100000000
assert_min_rows atlas_anchors 100000
assert_min_rows atlas_connections 100000
assert_min_rows atlas_files 1000

assert_query "the tables hold what the ledger says was inserted" "
    SELECT (SELECT sum(rows_loaded) FROM \`$DB\`.atlas_files FINAL) = (
        (SELECT count() FROM \`$DB\`.atlas_probes) +
        (SELECT count() FROM \`$DB\`.atlas_measurements) +
        (SELECT count() FROM \`$DB\`.atlas_anchors) +
        (SELECT count() FROM \`$DB\`.atlas_anchor_measurements) +
        (SELECT count() FROM \`$DB\`.atlas_connections))"
assert_query "a day appears once per kind in the ledger" "
    SELECT count() = uniqExact((kind, stem)) FROM \`$DB\`.atlas_files FINAL"
assert_query "all four kinds are loaded" "
    SELECT uniqExact(kind) = 4 FROM \`$DB\`.atlas_files FINAL"

assert_query "a probe appears once per day" "
    SELECT count() = uniqExact(id) FROM \`$DB\`.atlas_probes
    WHERE snapshot_date = (SELECT max(snapshot_date) FROM \`$DB\`.atlas_probes)"
assert_query "a measurement appears once per day" "
    SELECT count() = uniqExact(msm_id) FROM \`$DB\`.atlas_measurements
    WHERE snapshot_date = (SELECT max(snapshot_date) FROM \`$DB\`.atlas_measurements)"

# Coordinates: the anchor files store radians and the loader converts them. If that ever stops
# happening, every anchor lands within a degree and a half of Null Island and nothing else notices.
assert_query "anchor coordinates are degrees, not radians" "
    SELECT max(abs(latitude)) > 10 AND max(abs(longitude)) > 10 FROM \`$DB\`.atlas_anchors
    WHERE latitude IS NOT NULL"
# Almost all of them. Coordinates are typed in by the host and RIPE does not validate them:
# one anchor of 333,491 sits at (2300.68, 2523.20), and 1,757 probe rows of 117 million carry a latitude outside +/-90 and 1,608 a
# longitude outside +/-180, with values like 2446.95 and -4851.04 - somebody entered degrees
# and minutes, or metres. It is upstream data rather than a load error, so the bound is a rate
# that a real breakage (a swapped or misread column) would blow through.
assert_query "all but one anchor coordinate is on the planet" "
    SELECT countIf(abs(latitude) > 90 OR abs(longitude) > 180) <= 1 FROM \`$DB\`.atlas_anchors WHERE latitude IS NOT NULL"
assert_query "all but a handful of probe coordinates are on the planet" "
    SELECT countIf(abs(latitude) > 90 OR abs(longitude) > 180) / count() < 0.0001
    FROM \`$DB\`.atlas_probes WHERE latitude IS NOT NULL"

# A probe's address is published only when its host made it public. Addresses on non-public probes
# would mean the loader had read the wrong field.
assert_query "non-public probes carry no address" "
    SELECT countIf(NOT is_public AND address_v4 IS NOT NULL) = 0 FROM \`$DB\`.atlas_probes"
assert_query "probe status names match their codes" "
    SELECT countIf(status = 1 AND status_name != 'Connected') = 0 FROM \`$DB\`.atlas_probes"
assert_query "the built-in measurements are in the catalogue" "
    SELECT countIf(msm_id = 1001) > 0 FROM \`$DB\`.atlas_measurements"
assert_query "measurement types are the ones Atlas defines" "
    SELECT countIf(type NOT IN ('ping','traceroute','dns','sslcert','http','ntp','wifi',
                                'connection','traffic')) = 0
    FROM \`$DB\`.atlas_measurements"
# 0 as well as 4 and 6: the connection and traffic measurement types are not addressed at an
# IP family at all and Atlas writes a zero for them. 7,814 rows.
assert_query "address families are 4, 6 or unspecified" "
    SELECT countIf(af NOT IN (0, 4, 6)) = 0 FROM \`$DB\`.atlas_measurements"
assert_query "connection events are one of the two" "
    SELECT uniqExact(event) = 2 FROM \`$DB\`.atlas_connections"
assert_query "probes first connected after Atlas existed" "
    SELECT min(first_connected) >= toDateTime('2010-01-01 00:00:00') FROM \`$DB\`.atlas_probes
    WHERE first_connected IS NOT NULL"

# The connection dumps age out after about thirty days. Falling behind by more than that loses
# hours that cannot be fetched again, so staleness here is a real alarm rather than a nag.
assert_fresh atlas_connections timestamp '3 DAY'
assert_fresh atlas_probes snapshot_date '4 DAY'
monitor_finish
