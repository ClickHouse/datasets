#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# A frozen release (2023-08-20, MD5-checked at download), so every count is exact.
t() { echo "\`$DB\`.gauquelin_$1"; }
assert_query "persons: the dump's 25,869 rows" "SELECT count() = 25869 FROM $(t persons)"
assert_query "records: the dump's 36,555 history entries" "SELECT count() = 36555 FROM $(t records)"
assert_query "groups: the dump's 166 rows" "SELECT count() = 166 FROM $(t groups)"
assert_query "issues: the dump's 2,327 rows" "SELECT count() = 2327 FROM $(t issues)"
assert_query "sources: the dump's 48 rows" "SELECT count() = 48 FROM $(t sources)"

assert_unique gauquelin_persons id
assert_unique gauquelin_persons slug
assert_unique gauquelin_records "person_id, seq"
assert_query "every record and issue belongs to a person" "
    SELECT (SELECT count() FROM $(t records) WHERE person_id NOT IN (SELECT id FROM $(t persons))) = 0
       AND (SELECT count() FROM $(t issues) WHERE person_id NOT IN (SELECT id FROM $(t persons))) = 0"
assert_query "every sample has as many members as the source counts" "
    SELECT count() = 0 FROM $(t groups) AS g
    LEFT JOIN (SELECT g AS slug, count() AS n FROM $(t persons) ARRAY JOIN groups AS g GROUP BY g) AS p ON p.slug = g.slug
    WHERE g.type = 'history' AND g.persons != p.n"
# The source counts 24,539 births with a time by the length of the string; five of those cannot be
# read as a date and a time (1893-12-47, 1774-03-Q3 and the like).
assert_query "24,534 birth times were read, 21,483 of them as a moment in UT" "
    SELECT countIf(birth_time_known) = 24534 AND countIf(birth_julian_day IS NOT NULL) = 21483 FROM $(t persons)"
assert_query "births are inside 1572 .. 1963" "
    SELECT min(birth_date) = '1572-06-30' AND max(birth_date) = '1963-11-05' AND countIf(birth_date IS NULL) = 4 FROM $(t persons)"
assert_query "Ertel's Mars sectors are 1 .. 36 for all 4,384 athletes" "
    SELECT count() = 4384 AND min(toUInt8(raw['MARS'])) = 1 AND max(toUInt8(raw['MARS'])) = 36
    FROM $(t records) WHERE source = '3a_sports'"
monitor_finish
