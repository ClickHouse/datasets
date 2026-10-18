#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows rbn_spots 1200000000
assert_min_rows rbn_files 200

# Three counters, and the third one is not ours. Most daily files end with a footer line - "(402741
# rows)" - written by whatever generates them, so the source states how many rows it sent. The
# ledger states how many we inserted. The table states how many are there. All three agreeing is a
# much stronger claim than any two.
assert_query "the table holds what the ledger says was inserted" "
    SELECT (SELECT count() FROM \`$DB\`.rbn_spots)
         = (SELECT sum(rows_loaded) FROM \`$DB\`.rbn_files FINAL)"
# Not equality over the whole table: the footer line arrived part way through June 2010. Before it
# there is none at all, so source_rows is 0 and the total is short by those months; June 2010 has
# it on some days and not others; from July 2010 every single month agrees to the row. So the
# global claim is an inequality and the exact one is scoped to where the footer is universal.
assert_query "we loaded at least as many rows as the files claimed to contain" "
    SELECT sum(rows_loaded) >= sum(source_rows) FROM \`$DB\`.rbn_files FINAL"
assert_query "every month since July 2010 matches the count the files state" "
    SELECT countIf(source_rows != rows_loaded) = 0
    FROM \`$DB\`.rbn_files FINAL WHERE month >= toDate('2010-07-01')"
assert_query "no month before July 2010 claims more rows than we loaded" "
    SELECT countIf(source_rows > rows_loaded) = 0
    FROM \`$DB\`.rbn_files FINAL WHERE month < toDate('2010-07-01')"
assert_query "a month appears once in the ledger" "
    SELECT count() = uniqExact(month) FROM \`$DB\`.rbn_files FINAL"
assert_query "no day is claimed twice within a month" "
    SELECT countIf(length(days) != length(arrayDistinct(days))) = 0 FROM \`$DB\`.rbn_files FINAL"

# The months in the table are exactly the months the ledger says were loaded. This used to read
# the partition list out of system.parts, which was free; the table is not partitioned any more,
# so it reads the timestamps instead. That is a scan of one column - `time` leads the sort key and
# compresses to a few gigabytes - which is a fair price once a day for the check that catches both
# a month that silently failed to load and rows landing in a month nobody asked for.
assert_query "the months in the table are exactly the months the ledger loaded" "
    SELECT (SELECT arraySort(groupUniqArray(toYYYYMM(time))) FROM \`$DB\`.rbn_spots)
         = (SELECT arraySort(groupUniqArray(toUInt32(formatDateTime(month, '%Y%m')))) FROM \`$DB\`.rbn_files FINAL)"

# What a skimmer reports. These are wide bounds that catch a shifted column, not a quiet day.
assert_query "spot types are the four RBN publishes" "
    SELECT countIf(spot_type NOT IN ('CQ', 'DX', 'BEACON', 'NCDXF B')) / count() < 0.001
    FROM \`$DB\`.rbn_spots"
# The full set, and it took the whole archive to find it rather than one recent day: RBN labelled
# phase-shift keying BPSK and QPSK in 2012-2013 (734,588 and 3,292 rows) before settling on PSK31
# and PSK63, and there are four rows of 'OTHER'. '' is in the list because the 2009-2010 files have
# no mode column at all - see the two layouts in lib.sh. Those years were CW skimmers and nothing
# else, but the file did not say so and the loader does not pretend it did.
assert_query "modes are the ones a skimmer can decode" "
    SELECT countIf(tx_mode NOT IN ('', 'CW', 'RTTY', 'BPSK', 'QPSK', 'PSK31', 'PSK63', 'PSK125',
                                   'FM', 'FT8', 'FT4', 'OTHER')) / count() < 0.0001
    FROM \`$DB\`.rbn_spots"
assert_query "the mode is only ever missing before 2011" "
    SELECT max(time) < toDateTime('2011-01-01 00:00:00') FROM \`$DB\`.rbn_spots WHERE tx_mode = ''"
assert_query "frequencies are inside the amateur spectrum" "
    SELECT countIf(frequency_khz < 100 OR frequency_khz > 1300000) / count() < 0.001
    FROM \`$DB\`.rbn_spots"
# CW is sent by hand or machine between about 5 and 60 words per minute. Non-CW modes report 0.
assert_query "CW sending speeds are plausible" "
    SELECT countIf(speed_wpm > 100) / count() < 0.0001
    FROM \`$DB\`.rbn_spots WHERE tx_mode = 'CW'"
assert_query "continents are continents" "
    SELECT countIf(tx_continent NOT IN ('', 'AF', 'AN', 'AS', 'EU', 'NA', 'OC', 'SA')) = 0
    FROM \`$DB\`.rbn_spots WHERE time >= today() - INTERVAL 30 DAY"
# The band label and the frequency have to agree, because they come from different parts of the
# skimmer and a mismatch would mean one of them was read from the wrong column.
assert_query "the band label agrees with the frequency" "
    SELECT countIf(band = '20m' AND (frequency_khz < 13900 OR frequency_khz > 14400)) / countIf(band = '20m') < 0.001
    FROM \`$DB\`.rbn_spots"

# Shape of the history. RBN started on 2009-02-21 and runs to yesterday.
assert_query "the archive starts in February 2009" "
    SELECT min(month) = toDate('2009-02-01') FROM \`$DB\`.rbn_files FINAL"
assert_query "the ledger has no missing months" "
    SELECT count() = dateDiff('month', min(month), max(month)) + 1 FROM \`$DB\`.rbn_files FINAL"
# Contest weekends are the busiest days of the year by a wide margin, every year, and they are the
# thing a partial load would flatten.
assert_query "the busiest day of a year is at least three times the median day" "
    SELECT countIf(mx < med * 3) = 0 FROM (
        SELECT toYear(d) AS y, max(c) AS mx, median(c) AS med FROM (
            SELECT toDate(time) AS d, count() AS c FROM \`$DB\`.rbn_spots
            WHERE time >= toDate('2012-01-01') AND time < toStartOfYear(today())
            GROUP BY d)
        GROUP BY y)"

assert_fresh rbn_spots time '3 DAY'
monitor_finish
