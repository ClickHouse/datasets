#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

M="\`$DB\`.openaq_measurements"
L="\`$DB\`.openaq_locations"
F="\`$DB\`.openaq_files"

# 3,142,510,955 rows from 25.7 million files after the first full load on 2026-11-23, the same
# with and without FINAL. The archive only grows; a count below this means rows went missing.
assert_min_rows openaq_measurements 3100000000
assert_min_rows openaq_locations 20000
assert_min_rows openaq_licenses 5

# Against the source's own count, not ours: the last listing of the archive said how many files
# the loadable locations have, and the ledger must hold nearly all of them. A row count, a date
# range or a per-country share is satisfied by a fraction of the data; this is not. Not exact,
# because files appear between the listing and the check.
listed="$(state_get loadable_files 0)"
assert_query "the ledger holds the files the archive listed for loadable locations ($listed)" "
    SELECT $listed > 0 AND uniqExact(path) >= 0.995 * $listed FROM $F"

# The licence gate: nothing from a location whose recorded licence forbids commercial use or
# redistribution. A location the API later re-licenses leaves its old rows behind, and this is
# what notices. (Locations the API does not know are loaded by decision - see lib.sh.)
assert_query "no measurements from locations excluded by licence" "
    SELECT count() = 0 FROM $M
    WHERE location_id IN (SELECT id FROM $L WHERE NOT included)"

# OpenAQ writes a day's file 72 hours after the day ends; anything older than a week is a stall.
assert_query "measurements at most 7 days old" "SELECT max(datetime) >= now() - INTERVAL 7 DAY FROM $M"
assert_query "no measurements from the future" "
    SELECT countIf(datetime > now() + INTERVAL 1 DAY) = 0 FROM $M WHERE datetime > now() - INTERVAL 30 DAY"
# The earliest rows are 2006-2008, from a Ghanaian research study (Jamestown, Nima) that OpenAQ
# imported; anything before 2000 is a parse gone wrong rather than history.
assert_query "nothing before 2000" "SELECT min(datetime) >= '2000-01-01' FROM $M"
# Every real offset is between UTC-12 and UTC+14, in quarter hours. The loader derives it from
# the timestamp text by position, so a format change would show here first.
assert_query "UTC offsets are real time zones" "
    SELECT countIf(utc_offset < -720 OR utc_offset > 840 OR utc_offset % 15 != 0) = 0 FROM $M"
# Except one defect of the source's own: 2,242 mobile-campaign locations in Korea and Hong Kong
# (2021-2022, none of them in the API) publish the longitude in both columns - lat = lon = 127.06
# - in 20,082,075 rows, loaded as published. Anything else off the globe is ours.
assert_query "coordinates are on the globe, but for the source's lat = lon rows" "
    SELECT countIf(NOT (lat BETWEEN -90 AND 90 AND lon BETWEEN -180 AND 180) AND lat != lon) = 0 FROM $M"
# The parameters people come for. A short list here means a provider or a column went missing.
assert_query "the core pollutants are all present in the last month" "
    SELECT hasAll(groupUniqArray(parameter), ['pm25', 'pm10', 'o3', 'no2', 'so2', 'co'])
    FROM $M WHERE datetime >= now() - INTERVAL 30 DAY"
monitor_finish
