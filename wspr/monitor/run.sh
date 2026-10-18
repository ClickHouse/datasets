#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows wspr_spots 11000000000
assert_min_rows wspr_files 200

# Two independent counters. A loader that exits zero having written nothing is the failure that
# matters here, and the ledger is the only thing that can see it.
assert_query "the table holds what the ledger says was inserted" "
    SELECT (SELECT count() FROM \`$DB\`.wspr_spots)
         = (SELECT sum(rows_loaded) FROM \`$DB\`.wspr_files FINAL)"
assert_query "a month is loaded once" "
    SELECT count() = uniqExact(month) FROM \`$DB\`.wspr_files FINAL"
# The months in the table are exactly the months the ledger says were loaded: nothing missing,
# and no month present that no file brought. This used to read the partition list out of
# system.parts, which was free; the table is not partitioned any more, so it reads the timestamps
# instead. Twelve billion of them, but `time` leads the sort key and the column compresses to
# about two gigabytes, which is a fair price once a day for the check that would catch a monthly
# file carrying a neighbouring month's rows.
assert_query "the months in the table are exactly the months the ledger loaded" "
    SELECT (SELECT arraySort(groupUniqArray(toYYYYMM(time))) FROM \`$DB\`.wspr_spots)
         = (SELECT arraySort(groupUniqArray(toUInt32(formatDateTime(month, '%Y%m')))) FROM \`$DB\`.wspr_files FINAL)"

# The physics. WSPR's own decoder limits are about -34 dB SNR at the bottom; anything claiming to
# have heard a signal at +60 dB over two thousand kilometres of ionosphere is a broken receiver,
# and a *lot* of them would mean the column had shifted.
assert_query "signal to noise ratios are in the range a WSPR decoder reports" "
    SELECT countIf(snr_db < -40 OR snr_db > 40) / count() < 0.0001 FROM \`$DB\`.wspr_spots"
assert_query "transmit power is a plausible dBm" "
    SELECT countIf(power_dbm < -30 OR power_dbm > 60) / count() < 0.0001 FROM \`$DB\`.wspr_spots"
assert_query "no path is longer than halfway round the planet" "
    SELECT max(distance_km) <= 20100 FROM \`$DB\`.wspr_spots"
assert_query "azimuths are degrees" "
    SELECT max(azimuth) <= 360 FROM \`$DB\`.wspr_spots"

# Maidenhead locators are two letters, two digits and optionally two letters. WSPR transmits the
# four-character form and the six-character one comes from the receiver's own configuration, so
# both are normal - a third length would mean the grid column had picked up something else.
assert_query "grid locators are 4 or 6 characters" "
    SELECT countIf(length(tx_grid) NOT IN (4, 6)) + countIf(length(rx_grid) NOT IN (4, 6)) = 0
    FROM \`$DB\`.wspr_spots WHERE time >= toStartOfMonth(now() - INTERVAL 7 MONTH)"
assert_query "grid locators are well formed" "
    SELECT countIf(NOT match(tx_grid, '^[A-R][A-R][0-9][0-9]([a-x][a-x])?\$')) / count() < 0.001
    FROM \`$DB\`.wspr_spots WHERE time >= toStartOfMonth(now() - INTERVAL 18 MONTH)"

# The bands are the amateur allocations WSPR uses, labelled by whole megahertz with 0 for 630 m
# and -1 for 2200 m. The junk in this column is real and in the source: a handful of rows a month
# carry a frequency of 10000.000000 MHz and a band of 32767, which is Int16 saturation upstream.
assert_query "nearly every spot is on a band WSPR uses" "
    SELECT countIf(band NOT IN (-1, 0, 1, 3, 5, 7, 10, 14, 18, 21, 24, 28, 50, 70, 144, 222, 432, 902, 1296)) / count() < 0.001
    FROM \`$DB\`.wspr_spots"
assert_query "the frequency agrees with the band it is labelled with" "
    SELECT countIf(abs(frequency_hz / 1000000 - band) > 1) / count() < 0.01
    FROM \`$DB\`.wspr_spots WHERE band >= 1"
# Negative frequencies exist - nine rows of February 2026 say -2 MHz - and the column is Int64 so
# that they survive as published. What would be a parse failure rather than a source quirk is a
# lot of them.
assert_query "negative frequencies are vanishingly rare" "
    SELECT countIf(frequency_hz < 0) / count() < 0.000001 FROM \`$DB\`.wspr_spots"

# Shape of the history: WSPR started in March 2008, and participation has only grown.
assert_query "the archive starts in March 2008" "
    SELECT min(month) = toDate('2008-03-01') FROM \`$DB\`.wspr_files FINAL"
assert_query "spots per year only ever grow" "
    SELECT countIf(n < prev) = 0 FROM (
        SELECT y, n, lagInFrame(n) OVER (ORDER BY y) AS prev FROM (
            SELECT toYear(month) AS y, sum(rows_loaded) AS n
            FROM \`$DB\`.wspr_files FINAL WHERE toYear(month) BETWEEN 2009 AND toYear(today()) - 1
            GROUP BY y)
        ORDER BY y)"

# Not assert_fresh. The archive stopped on 2026-05-01 and this dataset is honest about ending
# there; a freshness check would page every night about something nobody here can fix, and the
# update script already looks for the morning it restarts. What can be checked instead is that
# there is no hole: every month from the first to the last is in the ledger. That is the shape a
# backfill which died halfway leaves behind, and it is true whatever the archive does next.
assert_query "the ledger has no missing months" "
    SELECT count() = dateDiff('month', min(month), max(month)) + 1 FROM \`$DB\`.wspr_files FINAL"
assert_query "the backfill reached the end of the archive" "
    SELECT max(month) >= toDate('2026-05-01') FROM \`$DB\`.wspr_files FINAL"
monitor_finish
