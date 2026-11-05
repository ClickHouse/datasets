#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows acs_pums_person 35000000
assert_min_rows acs_pums_household 16000000
assert_min_rows acs_pums_variables 4000
assert_min_rows acs_pums_labels 40000
assert_min_rows acs_pums_files 800

# The ledger against the tables: two independent counts of the same inserts.
for t in person household; do
    assert_query "the ledger and acs_pums_$t agree on how many rows there are" "
        WITH (SELECT sum(rows) FROM \`$DB\`.acs_pums_files FINAL WHERE record_type = '$t') AS claimed,
             (SELECT count() FROM \`$DB\`.acs_pums_$t) AS actual
        SELECT claimed > 0 AND actual = claimed"
done
assert_query "a published file was loaded once" "
    SELECT count() = uniqExact((vintage, period, record_type, state)) FROM \`$DB\`.acs_pums_files FINAL"
# Every row of a file went in, or none of it did: the loader refuses a partial insert.
assert_query "no file was loaded partially" "
    SELECT countIf(rows != source_rows AND rows != 0) = 0 FROM \`$DB\`.acs_pums_files FINAL"

# A new vintage can add columns, and the tables will not have them. The INSERT names its columns,
# so an unknown one is dropped rather than shifting the rest - the safe failure, but still a
# column silently missing. The dictionary says what should be there; system.columns says what is.
assert_query "every variable the dictionary describes has a column to go in" "
    SELECT count() = 0 FROM (
        SELECT DISTINCT name FROM \`$DB\`.acs_pums_variables FINAL WHERE record_type = 'person'
        EXCEPT SELECT name FROM system.columns WHERE database = '$DB' AND table = 'acs_pums_person')"
assert_query "every household variable has a column too" "
    SELECT count() = 0 FROM (
        SELECT DISTINCT name FROM \`$DB\`.acs_pums_variables FINAL WHERE record_type = 'household'
        EXCEPT SELECT name FROM system.columns WHERE database = '$DB' AND table = 'acs_pums_household')"

# The sample is not a Census, and the weights are what make it one. A 1-year file weights up to
# the US population of that year - about 335 million in 2024, of whom 330 million are in the 50
# states and DC and 3 million in Puerto Rico. If this ever stops being true the weights have been
# read as something else.
assert_query "the person weights sum to the population of the United States" "
    SELECT sum(PWGTP) BETWEEN 300000000 AND 360000000
    FROM \`$DB\`.acs_pums_person WHERE vintage = 2024 AND period = '1-Year'"
assert_query "the housing weights sum to the housing stock" "
    SELECT sum(WGTP) BETWEEN 120000000 AND 160000000
    FROM \`$DB\`.acs_pums_household WHERE vintage = 2024 AND period = '1-Year'"
# The 5-year file is five times the sample and the same population: its weights are annual
# averages, not five years added together.
assert_query "the five-year weights are an average year, not five of them" "
    WITH (SELECT sum(PWGTP) FROM \`$DB\`.acs_pums_person WHERE period = '5-Year') AS five,
         (SELECT sum(PWGTP) FROM \`$DB\`.acs_pums_person WHERE vintage = 2024 AND period = '1-Year') AS one
    SELECT abs(five - one) / one < 0.1"
assert_query "the five-year sample really is about five times the one-year sample" "
    WITH (SELECT count() FROM \`$DB\`.acs_pums_person WHERE period = '5-Year') AS five,
         (SELECT count() FROM \`$DB\`.acs_pums_person WHERE vintage = 2024 AND period = '1-Year') AS one
    SELECT five / one BETWEEN 4 AND 6"
# Eighty replicate weights, which is what a standard error needs. They average to the main weight.
assert_query "the eighty replicate weights are there and centred on the main one" "
    SELECT abs(avg((PWGTP1 + PWGTP20 + PWGTP40 + PWGTP60 + PWGTP80) / 5) - avg(PWGTP)) / avg(PWGTP) < 0.05
    FROM \`$DB\`.acs_pums_person WHERE vintage = 2024 AND period = '1-Year'"
# And they go negative, which is the whole reason they are signed. Successive-difference
# replication produces the odd negative weight - Alaska 2017 has three, the lowest -8 - while the
# main weight never does. A load that typed these unsigned fails outright; one that clamped them
# at zero would silently corrupt every standard error computed from them. Both halves asserted.
assert_query "replicate weights go negative and main weights do not" "
    SELECT countIf(PWGTP1 < 0 OR PWGTP4 < 0 OR PWGTP40 < 0) > 0 AND min(PWGTP) >= 0
    FROM \`$DB\`.acs_pums_person"

# Coverage: fifty states, DC and Puerto Rico, in every vintage loaded - with exactly one
# exception, which is upstream and not ours.
#
# 2018 1-Year household Illinois cannot be downloaded. The file is listed in the Census Bureau's
# own directory index, but every request for csv_hil.zip in that one directory comes back as a
# 247-byte HTML page from their web application firewall ("Request Rejected ... your support
# ID is"), with HTTP 200, regardless of client or user agent. The same state in 2017, 2019 and
# 2024 downloads, the person file for that same state-year downloads, and every other state in
# 2018 downloads. So it is one rejected URL, not a pattern, and nothing this side can fix.
#
# Named explicitly rather than tolerated as "one gap", so that a second gap anywhere still fails.
assert_query "every vintage covers all fifty states, DC and Puerto Rico, bar one upstream refusal" "
    SELECT countIf(n != 52) = 0
    FROM (SELECT vintage, period, record_type, count() AS n
          FROM \`$DB\`.acs_pums_files FINAL WHERE rows > 0
          GROUP BY vintage, period, record_type
          HAVING NOT (vintage = 2018 AND period = '1-Year' AND record_type = 'household' AND n = 51))"
# And the exception itself, asserted, so that the day the Census Bureau unblocks the file this
# says so instead of staying quietly green with a hole in it.
assert_query "the one known gap is still exactly 2018 1-Year household Illinois" "
    SELECT count() = 0 FROM \`$DB\`.acs_pums_files FINAL
    WHERE vintage = 2018 AND period = '1-Year' AND record_type = 'household' AND state = 'il'"
# 2020 has no 1-year file - the Bureau did not release standard 2020 1-year estimates - and that
# gap must stay a gap rather than being filled by something mislabelled.
assert_query "there is no 2020 one-year sample, because the Bureau did not publish one" "
    SELECT count() = 0 FROM \`$DB\`.acs_pums_person WHERE vintage = 2020 AND period = '1-Year'"

# Demography. These are the checks that would notice a column shifted by one.
assert_query "ages are plausible and the median American is about forty" "
    SELECT min(AGEP) >= 0 AND max(AGEP) <= 100
       AND quantileExactWeighted(0.5)(AGEP, PWGTP) BETWEEN 35 AND 45
    FROM \`$DB\`.acs_pums_person WHERE vintage = 2024 AND period = '1-Year'"
assert_query "the sexes are about half and half" "
    SELECT sumIf(PWGTP, SEX = '1') / sumIf(PWGTP, SEX = '2') BETWEEN 0.9 AND 1.1
    FROM \`$DB\`.acs_pums_person WHERE vintage = 2024 AND period = '1-Year'"
# A third of adults hold a bachelor's degree or better: SCHL 21 and above.
assert_query "about a third of adults have a degree" "
    SELECT sumIf(PWGTP, toInt32OrZero(SCHL) >= 21) / sum(PWGTP) BETWEEN 0.25 AND 0.45
    FROM \`$DB\`.acs_pums_person WHERE vintage = 2024 AND period = '1-Year' AND AGEP >= 25"
assert_query "household income has a plausible median" "
    SELECT quantileExactWeighted(0.5)(HINCP, WGTP) BETWEEN 50000 AND 120000
    FROM \`$DB\`.acs_pums_household WHERE vintage = 2024 AND period = '1-Year' AND HINCP > 0"

# The labels are what make the codes readable, so they have to actually join.
assert_query "the education codes in the data all have labels" "
    SELECT count() = 0 FROM (
        SELECT DISTINCT SCHL FROM \`$DB\`.acs_pums_person
        WHERE vintage = 2024 AND period = '1-Year' AND SCHL != ''
        EXCEPT SELECT lo FROM \`$DB\`.acs_pums_labels FINAL
        WHERE vintage = 2024 AND period = '1-Year' AND name = 'SCHL' AND is_range = 0)"
# A range is not a category. Income labels cover a span; education labels do not.
assert_query "ranges and categories are told apart" "
    SELECT countIf(is_range = 1 AND lo = hi) = 0 AND countIf(is_range = 0 AND lo != hi) = 0
    FROM \`$DB\`.acs_pums_labels FINAL"

# SERIALNO joins a person to their home, and is unique only within a vintage and period.
assert_query "a housing record appears once per vintage" "
    SELECT count() = uniqExact((vintage, period, SERIALNO)) FROM \`$DB\`.acs_pums_household"
assert_query "every person belongs to a housing record" "
    WITH (SELECT count() FROM \`$DB\`.acs_pums_person p
          LEFT ANTI JOIN \`$DB\`.acs_pums_household h
              ON h.vintage = p.vintage AND h.period = p.period AND h.SERIALNO = p.SERIALNO
          WHERE p.vintage = 2024 AND p.period = '1-Year') AS orphans
    SELECT orphans = 0"

assert_query "the vintages run from 2017 to the most recent published year" "
    SELECT min(vintage) <= 2017 AND max(vintage) >= 2023 FROM \`$DB\`.acs_pums_person"
# No assert_fresh: PUMS is published once a year. See update/run.sh.
monitor_finish
