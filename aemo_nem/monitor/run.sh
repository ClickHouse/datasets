#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
D="\`$DB\`"
assert_min_rows aemo_files 25000
# The archive of a month appears by the middle of the next one.
assert_query "the newest archive is at most 48 days behind" "SELECT max(archive_month) >= toStartOfMonth(today() - 48) FROM $D.aemo_files"
assert_query "no month of the archive is missing" "
    SELECT uniqExact(archive_month) = dateDiff('month', min(archive_month), max(archive_month)) + 1 AND min(archive_month) = '2009-07-01'
    FROM $D.aemo_files WHERE table = 'aemo_dispatchload'"
# The ledger against the table. These two do not repeat rows between months.
for t in aemo_dispatchload aemo_dispatch_unit_scada; do
    assert_query "$t holds what its files held" "
        SELECT abs((SELECT uniq(duid, settlementdate) FROM $D.$t WHERE archive_month = m) / (SELECT sum(rows) FROM $D.aemo_files FINAL WHERE table = '$t' AND archive_month = m) - 1) < 0.02
        FROM (SELECT max(archive_month) AS m FROM $D.aemo_files WHERE table = '$t')"
done
assert_query "five regions, every five minutes of the last month" "
    SELECT uniqExact(regionid) = 5 AND uniqExact(settlementdate) = 288 * toDayOfMonth(toLastDayOfMonth(max(archive_month)))
    FROM $D.aemo_dispatchprice WHERE archive_month = (SELECT max(archive_month) FROM $D.aemo_files WHERE table = 'aemo_dispatchprice') AND intervention = 0"
# The market's floor is -1,000 dollars; its cap rises every July and passed 20,000 in 2025.
assert_query "prices are inside the market's limits" "SELECT min(rrp) >= -1000 AND max(rrp) BETWEEN 9000 AND 30000 FROM $D.aemo_dispatchprice"
assert_query "demand of the whole market is 10 to 40 GW" "
    SELECT min(d) > 8000 AND max(d) < 45000 FROM (SELECT sum(totaldemand) AS d FROM $D.aemo_dispatchregionsum
    WHERE intervention = 0 AND archive_month >= today() - 100 GROUP BY settlementdate)"
# Times are market time, UTC+10 all year. Read in any other zone, the sun would be up at the wrong hour.
assert_query "the sun shines at noon and not at midnight" "
    SELECT avgIf(power, toHour(interval_datetime) = 12) > 1000 AND avgIf(power, toHour(interval_datetime) = 0) < 1
    FROM $D.aemo_rooftop_pv_actual WHERE regionid = 'NSW1' AND archive_month >= today() - 400"
monitor_finish
