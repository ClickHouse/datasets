#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# 17,498,032 on 2026-11-27; every year adds 1.2-1.6 M.
assert_min_rows nadac 17000000

# The ledger has to agree with the table. The build replaces rather than appends, so a mismatch
# is not a double count - it is a swap that did not finish, or a ledger row for a failed build.
assert_query "the newest build's per-year rows sum to the table" "
    SELECT (SELECT sum(rows) FROM \`$DB\`.nadac_files
            WHERE loaded_at = (SELECT max(loaded_at) FROM \`$DB\`.nadac_files))
         = (SELECT count() FROM \`$DB\`.nadac)"
assert_query "every year since 2013 is in the newest build" "
    SELECT countIf(rows > 0) >= toYear(now()) - 2013 FROM \`$DB\`.nadac_files
    WHERE loaded_at = (SELECT max(loaded_at) FROM \`$DB\`.nadac_files)"
assert_query "per-year counts match the ledger" "
    SELECT count() = 0 FROM (
        SELECT year, rows FROM \`$DB\`.nadac_files
        WHERE loaded_at = (SELECT max(loaded_at) FROM \`$DB\`.nadac_files)) AS l
    FULL JOIN (SELECT source_year AS year, count() AS n FROM \`$DB\`.nadac GROUP BY year) AS t USING (year)
    WHERE l.rows != t.n"

# One price per drug per weekly list. A repeat would be two years' files overlapping, or a build
# that read last week's copy of the current year alongside this week's.
assert_unique nadac "ndc, as_of_date"
# CMS publishes weekly; ten days of slack covers a holiday week and still catches a dead updater.
assert_query "the newest weekly list is recent" "
    SELECT max(as_of_date) >= today() - 10 FROM \`$DB\`.nadac"
# The first list is 2013-11-28. A date parsed day-first moves the first list into May, which is
# how parseDateTimeBestEffort read this source - the reason the loader names the format.
assert_query "the first weekly list is 2013-11-28" "
    SELECT min(as_of_date) = '2013-11-28' FROM \`$DB\`.nadac"
assert_query "every list is a week apart, give or take a holiday" "
    SELECT arrayMax(arrayDifference(arraySort(groupArray(toInt32(d))))) <= 14
    FROM (SELECT DISTINCT as_of_date AS d FROM \`$DB\`.nadac)"
assert_query "a list holds the whole price list, not a fragment" "
    SELECT min(n) > 15000 FROM (SELECT as_of_date, count() AS n FROM \`$DB\`.nadac GROUP BY as_of_date)"
# A list can announce a price ahead of its effective date - 5,720 rows of 17.5 M on 2026-11-27,
# for example 2015-01-01 prices already in the 2014-12-31 list - but never more than a year ahead.
# Many more, or further out, means the date columns were read in the wrong order.
assert_query "prices announced ahead of time are rare and at most a year out" "
    SELECT countIf(effective_date > as_of_date) / count() < 0.001
       AND countIf(effective_date > as_of_date + 366) = 0 FROM \`$DB\`.nadac"
assert_query "the year a row came from is the year of its list" "
    SELECT countIf(toYear(as_of_date) != source_year) = 0 FROM \`$DB\`.nadac"

# Positional reading means a column shifted upstream would fill the wrong fields rather than
# empty ones; these catch it.
assert_query "NDCs are eleven digits" "
    SELECT countIf(NOT match(ndc, '^[0-9]{11}$')) = 0 FROM \`$DB\`.nadac"
assert_query "prices are positive" "
    SELECT countIf(nadac_per_unit <= 0) = 0 FROM \`$DB\`.nadac"
assert_query "pricing units are EA, ML or GM" "
    SELECT countIf(pricing_unit NOT IN ('EA', 'ML', 'GM')) = 0 FROM \`$DB\`.nadac"
assert_query "classification is one of the known codes" "
    SELECT countIf(classification_for_rate_setting NOT IN ('G', 'B', 'B-ANDA', 'B-BIO')) = 0 FROM \`$DB\`.nadac"
assert_query "every price has an explanation code" "
    SELECT countIf(empty(explanation_codes)) = 0 FROM \`$DB\`.nadac"
assert_query "descriptions are filled in" "
    SELECT countIf(ndc_description = '') = 0 FROM \`$DB\`.nadac"

monitor_finish
