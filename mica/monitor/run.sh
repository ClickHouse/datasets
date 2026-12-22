#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_fresh mica_trades time '3 HOUR'
assert_fresh mica_candles time '3 HOUR'
assert_query "the register of today or yesterday is loaded" "SELECT max(snapshot_date) >= today() - 2 AND count() >= 300 FROM \`$DB\`.mica_casps FINAL"
assert_query "at least 200 markets traded in the last day" "SELECT uniq(market) >= 200 FROM \`$DB\`.mica_trades WHERE time >= now() - INTERVAL 1 DAY"
assert_query "bitcoin prices go back to 2011" "SELECT min(time) < '2011-09-01' FROM \`$DB\`.mica_candles WHERE market = 'btcusd'"
assert_query "the high is the high and the low is the low" "
    SELECT countIf(high < greatest(open, close) OR low > least(open, close)) = 0 FROM \`$DB\`.mica_candles WHERE time >= now() - INTERVAL 30 DAY"
# The two tables come from different endpoints. A minute whose trades were all collected has the volume its candle says.
assert_query "the volume of the trades is the volume of the candles" "
    SELECT abs(sum(t.v) / sum(c.volume) - 1) < 0.001 FROM
        (SELECT market, toStartOfMinute(time) AS m, toFloat64(sum(amount)) AS v FROM \`$DB\`.mica_trades FINAL
         WHERE market = 'btceur' AND time >= toStartOfHour(now() - INTERVAL 20 HOUR) AND time < toStartOfHour(now() - INTERVAL 2 HOUR) GROUP BY market, m) AS t
        FULL JOIN (SELECT market, time AS m, toFloat64(volume) AS volume FROM \`$DB\`.mica_candles FINAL
         WHERE market = 'btceur' AND time >= toStartOfHour(now() - INTERVAL 20 HOUR) AND time < toStartOfHour(now() - INTERVAL 2 HOUR)) AS c USING (market, m)"
monitor_finish
