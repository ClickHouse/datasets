#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

M="\`$DB\`.openaq_measurements"
L="\`$DB\`.openaq_locations"
F="\`$DB\`.openaq_files"

# 25.7 million files at ~330 rows each - ~8.5 billion rows - counted 2026-11-22, of which an
# unknown share is excluded by licence; the floor is set to be met with room once that is known.
assert_min_rows openaq_measurements 3000000000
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
assert_query "the archive starts no earlier than OpenAQ does" "SELECT min(datetime) >= '2013-01-01' FROM $M"
# Every real offset is between UTC-12 and UTC+14, in quarter hours. The loader derives it from
# the timestamp text by position, so a format change would show here first.
assert_query "UTC offsets are real time zones" "
    SELECT countIf(utc_offset < -720 OR utc_offset > 840 OR utc_offset % 15 != 0) = 0 FROM $M"
assert_query "coordinates are on the globe" "
    SELECT countIf(NOT (lat BETWEEN -90 AND 90 AND lon BETWEEN -180 AND 180)) = 0 FROM $M"
# The parameters people come for. A short list here means a provider or a column went missing.
assert_query "the core pollutants are all present in the last month" "
    SELECT hasAll(groupUniqArray(parameter), ['pm25', 'pm10', 'o3', 'no2', 'so2', 'co'])
    FROM $M WHERE datetime >= now() - INTERVAL 30 DAY"
monitor_finish
