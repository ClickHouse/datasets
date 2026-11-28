#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

NEWEST="(SELECT max(loaded_at) FROM \`$DB\`.faa_registry_builds)"

# Every table against the FAA's own count: the records in its file, as the newest build counted
# them, less the lines it skipped. A swap that did not happen, or a table left from another day,
# shows up here and nowhere else.
for t in faa_aircraft faa_deregistered faa_aircraft_models faa_engines faa_dealers faa_documents faa_reserved; do
    assert_query "$t holds every record of the newest build's file" "
        SELECT (SELECT rows FROM \`$DB\`.faa_registry_builds WHERE loaded_at = $NEWEST AND \`table\` = '$t')
             = (SELECT count() FROM \`$DB\`.\`$t\`)
           AND (SELECT records - skipped = rows FROM \`$DB\`.faa_registry_builds WHERE loaded_at = $NEWEST AND \`table\` = '$t')"
done
assert_query "the newest build read all seven files" "
    SELECT count() = 7 FROM \`$DB\`.faa_registry_builds WHERE loaded_at = $NEWEST"
assert_query "the layout check skipped almost nothing" "
    SELECT sum(skipped) <= 20 FROM \`$DB\`.faa_registry_builds WHERE loaded_at = $NEWEST"
# The FAA regenerates the files every night; a week covers a long weekend and a stuck CDN.
assert_query "the files are less than a week old" "
    SELECT max(file_date) >= today() - 7 FROM \`$DB\`.faa_registry_builds"

# Sizes on 2026-11-10: 318,990 registered, 383,755 cancelled, 94,207 models. The register has
# hovered around 300,000 for a decade; a third fewer would mean a truncated file.
assert_min_rows faa_aircraft 250000
assert_min_rows faa_deregistered 350000
assert_min_rows faa_aircraft_models 80000
assert_min_rows faa_engines 4000

assert_unique faa_aircraft n_number "one row per N-number on the register"
assert_query "N-numbers are one to five characters, digits first" "
    SELECT countIf(NOT match(n_number, '^[1-9][0-9A-Z]{0,4}\$')) = 0 FROM \`$DB\`.faa_aircraft"

# The Mode S code is given twice, in octal and in hex, eighty characters apart. A field read at
# the wrong position breaks the agreement between them before it breaks anything else.
assert_query "the octal and hex Mode S codes agree" "
    SELECT countIf(mode_s_code != '' AND icao24 != ''
                   AND leftPad(lower(hex(arraySum(arrayMap((c, i) -> toUInt32(c) * toUInt32(pow(8, 8 - i)),
                                     splitByString('', mode_s_code), range(1, 9))))), 6, '0') != icao24) = 0
    FROM \`$DB\`.faa_aircraft"
assert_query "icao24 is six lower-case hex digits" "
    SELECT countIf(icao24 != '' AND NOT match(icao24, '^[0-9a-f]{6}\$')) = 0 FROM \`$DB\`.faa_aircraft"
assert_query "nearly every registered aircraft has a Mode S address" "
    SELECT countIf(icao24 != '') / count() > 0.95 FROM \`$DB\`.faa_aircraft"
# US civil addresses are the block A00001-ADF7C7.
assert_query "the addresses are in the US block" "
    SELECT countIf(icao24 != '' AND NOT (icao24 >= 'a00001' AND icao24 <= 'adf7c7')) = 0 FROM \`$DB\`.faa_aircraft"

# Decoded codes: one the documentation does not list is kept as itself, so it shows up here.
assert_query "registrant types are the documented ones" "
    SELECT countIf(registrant_type NOT IN ('Individual','Partnership','Corporation','Co-Owned','Government','LLC',
                                           'Non-Citizen Corporation','Non-Citizen Co-Owned','')) = 0
    FROM \`$DB\`.faa_aircraft"
assert_query "aircraft types are the documented ones" "
    SELECT countIf(aircraft_type NOT IN ('Glider','Balloon','Blimp/Dirigible','Fixed wing single engine',
                                         'Fixed wing multi engine','Rotorcraft','Weight-shift-control',
                                         'Powered parachute','Gyroplane','Hybrid lift','Other')) = 0
    FROM \`$DB\`.faa_aircraft"
assert_query "engine types are the documented ones" "
    SELECT countIf(engine_type NOT IN ('None','Reciprocating','Turbo-prop','Turbo-shaft','Turbo-jet','Turbo-fan',
                                       'Ramjet','2 cycle','4 cycle','Unknown','Electric','Rotary')) = 0
    FROM \`$DB\`.faa_aircraft"

# Joins. Every registered aircraft's model code is in the code book; nearly every engine code is
# (a few hundred aircraft carry an engine code the book has dropped).
assert_query "every aircraft's model is in faa_aircraft_models" "
    SELECT countIf(aircraft_model_code NOT IN (SELECT code FROM \`$DB\`.faa_aircraft_models)) = 0
    FROM \`$DB\`.faa_aircraft"
assert_query "nearly every aircraft's engine is in faa_engines" "
    SELECT countIf(engine_model_code != '' AND engine_model_code NOT IN (SELECT code FROM \`$DB\`.faa_engines))
           / count() < 0.01
    FROM \`$DB\`.faa_aircraft"

# Dates. A year of manufacture written 0000 is loaded as NULL (150 aircraft on 2026-11-10). One in
# the future, or a register entry before the Air Commerce Act of
# 1926, is a column read from the wrong place.
assert_query "years of manufacture are plausible" "
    SELECT countIf(year_manufactured < 1900 OR year_manufactured > toYear(today()) + 1) = 0 FROM \`$DB\`.faa_aircraft"
assert_query "certificate dates are plausible" "
    SELECT countIf(certificate_issue_date < '1926-01-01' OR certificate_issue_date > today() + 1) = 0 FROM \`$DB\`.faa_aircraft"
# 12,541 of 383,755 cancellations (3.3%) have no date on 2026-11-10, nearly all of them records
# from before the registry was computerised.
assert_query "most cancellations have a date" "
    SELECT countIf(cancel_date IS NULL) / count() < 0.05 FROM \`$DB\`.faa_deregistered"

monitor_finish
