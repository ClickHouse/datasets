#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows lodes_xwalk 8000000
assert_min_rows lodes_rac 100000000
assert_min_rows lodes_wac 40000000
assert_min_rows lodes_od 2000000000
assert_min_rows lodes_files 4000

# The ledger against the tables. Three counts of the same inserts - what the file contained, what
# the ledger recorded, what is in the table - which is what catches a gzip that unpacked to
# nothing and an insert that returned having written none of it.
for t in od rac wac; do
    assert_query "the ledger and lodes_$t agree on how many rows there are" "
        WITH (SELECT sum(rows) FROM \`$DB\`.lodes_files FINAL WHERE dataset = '$t') AS claimed,
             (SELECT count() FROM \`$DB\`.lodes_$t) AS actual
        SELECT claimed > 0 AND actual = claimed"
done
assert_query "a published file was loaded once" "
    SELECT count() = uniqExact((dataset, state, part, year)) FROM \`$DB\`.lodes_files FINAL"

# The crosswalk is the join key for everything else, so it has to be complete and unique.
assert_query "every census block appears once in the crosswalk" "
    SELECT count() = uniqExact(tabblk2020) FROM \`$DB\`.lodes_xwalk"
# 52 named states plus the four island territories, which LEHD includes as geography and leaves
# unnamed because no LODES job data exists for them: FIPS 60 American Samoa, 66 Guam, 69 Northern
# Mariana Islands, 78 US Virgin Islands, 5,911 blocks between them.
assert_query "the crosswalk covers every state, Puerto Rico and the island territories" "
    SELECT uniqExact(st) = 56 AND countIf(stusps = '') > 0
    FROM \`$DB\`.lodes_xwalk"
assert_query "only the island territories are unnamed" "
    SELECT countIf(st NOT IN ('60', '66', '69', '78')) = 0
    FROM (SELECT DISTINCT st FROM \`$DB\`.lodes_xwalk WHERE stusps = '')"
# Latitude runs from American Samoa to Point Barrow. Longitude spans nearly the whole globe,
# because the Aleutians cross the antimeridian - Alaska's easternmost block is at +179.62 and its
# westernmost at -179.11. Any bound tighter than this is a bound that fails on Alaska.
assert_query "block centroids are on Earth, and the Aleutians cross the dateline" "
    SELECT min(blklatdd) > -15 AND max(blklatdd) < 72
       AND min(blklondd) >= -180 AND max(blklondd) <= 180
       AND countIf(blklatdd = 0 OR blklondd = 0) = 0
    FROM \`$DB\`.lodes_xwalk"
# The digits of a block code are positional - 2 state, 3 county, 6 tract, 4 block - which is what
# lets a query derive a tract or a block group without joining the crosswalk.
#
# Except in connecticut, where it is no longer true of the county. Connecticut abolished its
# eight counties as statistical units and replaced them with nine Councils of Governments, which
# the Census Bureau gave new FIPS codes (09110-09190) from the 2022 vintage. The crosswalk's
# `cty` carries those; the 2020 census block codes still carry the old county FIPS (09001,
# 09003, 09007, 09009, 09011). So all 49,926 Connecticut blocks "disagree" with their own block
# code about which county they are in, and both are right about different things.
#
# Deriving a county from a geocode therefore gives the pre-2022 county in Connecticut. Deriving
# a tract or a block group is unaffected, which is what lodes_rac's example query does.
#
# The assertion keeps its force everywhere else: 185 mismatches outside Connecticut, out of 6.96
# million blocks, which is decennial-restatement noise at the edges.
assert_query "the block code contains its county and tract, outside Connecticut" "
    SELECT countIf(leftPad(toString(intDiv(tabblk2020, 10000000000)), 5, '0') != cty) / count() < 0.001
       AND countIf(leftPad(toString(intDiv(tabblk2020, 10000)), 11, '0') != trct) / count() < 0.001
    FROM \`$DB\`.lodes_xwalk WHERE stusps != 'CT'"
# And Connecticut is checked the other way round, so that the day it goes back to agreeing - or
# some other state does the same thing - this says so rather than staying quietly green.
assert_query "Connecticut's blocks are coded to planning regions, not counties" "
    SELECT uniqExact(cty) = 9 AND countIf(NOT match(cty, '^091[1-9]0\$')) = 0
    FROM \`$DB\`.lodes_xwalk WHERE stusps = 'CT'"

# Every geocode in the fact tables must be a block the crosswalk knows. A handful will not be:
# LEHD and the crosswalk are built from the same vintage, so a miss is a real inconsistency, but
# a few thousand out of three billion is the sort of thing that happens at the edges of a
# decennial restatement.
assert_query "workplace blocks are blocks the crosswalk knows" "
    WITH (SELECT count() FROM \`$DB\`.lodes_wac w
          LEFT ANTI JOIN \`$DB\`.lodes_xwalk x ON x.tabblk2020 = w.w_geocode
          WHERE w.year = 2023) AS missing,
         (SELECT count() FROM \`$DB\`.lodes_wac WHERE year = 2023) AS total
    SELECT missing / total < 0.001"

# Main and AUX are complements. Every row of `main` has both ends in the same state; every row of
# `aux` has them in different states. If that ever stops being true the two files have been
# swapped, and every commute-flow query built on them is reversed.
assert_query "main is intra-state and aux is not" "
    SELECT countIf(part = 'main' AND w_state != h_state) = 0
       AND countIf(part = 'aux' AND w_state = h_state) = 0
    FROM (SELECT part, intDiv(w_geocode, 1000000000000) AS w_state,
                 intDiv(h_geocode, 1000000000000) AS h_state
          FROM \`$DB\`.lodes_od WHERE year = 2023 AND state = 'ri')"

# The segment columns are partitions of the total, which is the single most important thing to
# know about these files and the easiest to check: each group must sum to it exactly.
assert_query "the OD age, earnings and industry groups each sum to the total" "
    SELECT countIf(SA01 + SA02 + SA03 != S000) = 0
       AND countIf(SE01 + SE02 + SE03 != S000) = 0
       AND countIf(SI01 + SI02 + SI03 != S000) = 0
    FROM \`$DB\`.lodes_od WHERE year = 2023 AND state = 'ri'"
assert_query "the workplace breakdowns each sum to the total" "
    SELECT countIf(CA01 + CA02 + CA03 != C000) = 0
       AND countIf(CE01 + CE02 + CE03 != C000) = 0
       AND countIf(CR01 + CR02 + CR03 + CR04 + CR05 + CR07 != C000) = 0
       AND countIf(CT01 + CT02 != C000) = 0
       AND countIf(CS01 + CS02 != C000) = 0
    FROM \`$DB\`.lodes_wac WHERE year = 2023"
# Firm age and firm size are published and empty. Ten columns, CFA01..CFA05 and CFS01..CFS05,
# present in the header of every LODES8 workplace file and zero in every row of every state, year
# and job type that has been checked. They are kept because they are what the source publishes
# and because LEHD may fill them in again - and asserted to be zero so that the day they do, this
# fails and the README gets corrected instead of quietly going stale.
assert_query "firm age and firm size are still empty, as LODES8 publishes them" "
    SELECT max(CFA01 + CFA02 + CFA03 + CFA04 + CFA05
             + CFS01 + CFS02 + CFS03 + CFS04 + CFS05) = 0
    FROM \`$DB\`.lodes_wac"
assert_query "the twenty NAICS sectors sum to the total" "
    SELECT countIf(CNS01 + CNS02 + CNS03 + CNS04 + CNS05 + CNS06 + CNS07 + CNS08 + CNS09 + CNS10
                 + CNS11 + CNS12 + CNS13 + CNS14 + CNS15 + CNS16 + CNS17 + CNS18 + CNS19 + CNS20
                 != C000) = 0
    FROM \`$DB\`.lodes_wac WHERE year = 2023"
# Education is the exception: it is published only for workers aged 30 and over, so it sums to
# CA02 + CA03 rather than to C000. Worth asserting precisely because it is the one that breaks
# the pattern.
assert_query "education sums to the over-thirties, not to everyone" "
    SELECT countIf(CD01 + CD02 + CD03 + CD04 != CA02 + CA03) = 0
    FROM \`$DB\`.lodes_wac WHERE year = 2023"

# The two sides of the commute have to agree: the jobs in a block according to the workplace file
# are the jobs arriving at it according to the origin-destination file.
assert_query "the OD and workplace files agree on how many jobs a state has" "
    WITH (SELECT sum(S000) FROM \`$DB\`.lodes_od WHERE year = 2023 AND state = 'ri') AS od,
         (SELECT sum(C000) FROM \`$DB\`.lodes_wac WHERE year = 2023 AND state = 'ri') AS wac
    SELECT abs(od - wac) / wac < 0.001"

# Arithmetic and scale. US employment is 150-165 million; a year that lost a quarter of it has
# lost states rather than jobs.
assert_query "the country has about a hundred and sixty million jobs" "
    SELECT sum(C000) BETWEEN 120000000 AND 200000000
    FROM \`$DB\`.lodes_wac WHERE year = 2023"
assert_query "employment grew over twenty years and dipped in 2009 and 2020" "
    WITH (SELECT sum(C000) FROM \`$DB\`.lodes_wac WHERE year = 2003) AS y2003,
         (SELECT sum(C000) FROM \`$DB\`.lodes_wac WHERE year = 2008) AS y2008,
         (SELECT sum(C000) FROM \`$DB\`.lodes_wac WHERE year = 2010) AS y2010,
         (SELECT sum(C000) FROM \`$DB\`.lodes_wac WHERE year = 2019) AS y2019,
         (SELECT sum(C000) FROM \`$DB\`.lodes_wac WHERE year = 2020) AS y2020
    SELECT y2010 < y2008 AND y2020 < y2019 AND y2019 > y2003"
# A commute of more than a few thousand kilometres is someone whose employer reported a
# headquarters rather than a worksite. They are real rows and are kept, but they stay rare.
assert_query "most commutes are plausible distances" "
    SELECT countIf(km > 1000) / count() < 0.02
    FROM (SELECT greatCircleDistance(h.blklondd, h.blklatdd, w.blklondd, w.blklatdd) / 1000 AS km
          FROM \`$DB\`.lodes_od o
          INNER JOIN \`$DB\`.lodes_xwalk w ON w.tabblk2020 = o.w_geocode
          INNER JOIN \`$DB\`.lodes_xwalk h ON h.tabblk2020 = o.h_geocode
          WHERE o.year = 2023 AND o.state = 'ri')"

assert_query "the history runs from 2002 to the most recent published year" "
    SELECT min(year) = 2002 AND max(year) >= 2022 FROM \`$DB\`.lodes_wac"
# No assert_fresh: LEHD publishes once a year, two years in arrears. See update/run.sh.
monitor_finish
