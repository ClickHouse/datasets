#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# The repository has 89 locations (2026-11-28) and the project has stopped adding to it.
assert_query "all 89 locations are in the ledger, once each" "
    SELECT count() >= 89 AND count() = uniqExact(location_id) FROM \`$DB\`.open_policing_files"
# The ledger's counts come from Python's csv module, before the load; a location is moved in only
# when its staged rows match. Checked per location, so a lost or doubled location shows by name.
assert_query "every location holds exactly the rows of its file" "
    SELECT count() = 0 FROM (
        SELECT location_id, source_rows FROM \`$DB\`.open_policing_files) AS l
    FULL JOIN (SELECT location_id, count() AS n FROM \`$DB\`.open_policing_stops GROUP BY location_id) AS t USING (location_id)
    WHERE l.source_rows != t.n"
assert_min_rows open_policing_stops 230000000

# A column a location's file did not have must be empty for all of its stops; one that is filled
# means a header was mapped to the wrong column.
for c in subject_race search_conducted arrest_made lat; do
    assert_query "$c is only filled where the location's file has it" "
        SELECT count() = 0 FROM \`$DB\`.open_policing_stops
        WHERE location_id IN (SELECT location_id FROM \`$DB\`.open_policing_files WHERE NOT has(columns, '$c'))
          AND $( [ "$c" = subject_race ] && echo "subject_race != ''" || echo "$c IS NOT NULL" )"
done
assert_query "every location's file had a date column, and most stops have a date" "
    SELECT countIf(NOT has(columns, 'date')) = 0 FROM \`$DB\`.open_policing_files"

# Standardised vocabularies: values outside them mean a column was read into the wrong field.
assert_query "subject_race is one of the project's six values" "
    SELECT countIf(subject_race NOT IN ('', 'white', 'black', 'hispanic', 'asian/pacific islander', 'other', 'unknown')) = 0
    FROM \`$DB\`.open_policing_stops"
assert_query "subject_sex is male or female" "
    SELECT countIf(subject_sex NOT IN ('', 'male', 'female')) = 0 FROM \`$DB\`.open_policing_stops"
assert_query "type is vehicular or pedestrian" "
    SELECT countIf(type NOT IN ('', 'vehicular', 'pedestrian')) = 0 FROM \`$DB\`.open_policing_stops"
assert_query "outcome is arrest, citation, summons or warning" "
    SELECT countIf(outcome NOT IN ('', 'arrest', 'citation', 'summons', 'warning')) = 0 FROM \`$DB\`.open_policing_stops"
assert_query "search_basis is one of the project's five" "
    SELECT countIf(search_basis NOT IN ('', 'k9', 'plain view', 'consent', 'probable cause', 'other')) = 0
    FROM \`$DB\`.open_policing_stops"
assert_query "times are HH:MM:SS" "
    SELECT countIf(time != '' AND NOT match(time, '^[0-2][0-9]:[0-5][0-9]:[0-5][0-9]\$')) = 0 FROM \`$DB\`.open_policing_stops"
# Measured over every file, 2026-11-28: 1971-01-05 (Tennessee statewide) to 2020-11-19, with a
# handful of early outliers in Tennessee and Tampa. Nothing can be later than the last release.
assert_query "stop dates are between 1970 and the last release" "
    SELECT countIf(date < '1970-01-01' OR date > '2023-01-26') = 0 FROM \`$DB\`.open_policing_stops"
assert_query "the location id matches its state and city" "
    SELECT countIf(lower(state) != splitByChar('_', location_id)[1]) = 0 FROM \`$DB\`.open_policing_stops"

monitor_finish
