#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows iex_trades 3000000000
assert_min_rows iex_events 30000000
assert_min_rows iex_days 2400

# The ledger against the tables. The parser counted the messages in the capture; query_log
# counted what reached the table. Two numbers from different places, and the loader refuses a
# day where they disagree - so in the table they must be equal, not merely close.
assert_query "every day loaded all of the trades its capture held" "
    SELECT countIf(trades_loaded != trades) = 0 FROM \`$DB\`.iex_days FINAL WHERE trades > 0"
assert_query "the ledger and the trade table agree" "
    WITH (SELECT sum(trades_loaded) FROM \`$DB\`.iex_days FINAL) AS claimed,
         (SELECT count() FROM \`$DB\`.iex_trades) AS actual
    SELECT claimed > 0 AND actual = claimed"
assert_query "a trading day was loaded once" "
    SELECT count() = uniqExact((date, feed)) FROM \`$DB\`.iex_days FINAL"

# QUOTES ARE COUNTED AND NOT LOADED, and the count is the record of that decision. If it ever
# went to zero the parser would have stopped recognising the commonest message in the feed.
assert_query "quote updates are still being counted" "
    SELECT countIf(quote_updates = 0) = 0 FROM \`$DB\`.iex_days FINAL WHERE trades > 0"
assert_query "there really are about twenty-five quotes per trade" "
    SELECT sum(quote_updates) / sum(trades) BETWEEN 5 AND 200 FROM \`$DB\`.iex_days FINAL"

# Both capture formats parsed. The feed version changed from 1.5 to 1.6 in 2017 and the container
# from pcap to pcapng somewhere after that; a run that only understood one would show up as a
# long stretch of days with no trades. This check earned its keep: it caught twenty consecutive
# weekdays of November 2017 loaded from a 245-byte TOPS 1.5 stub while the real 1.6 capture sat
# beside it in the index at 619 MB.
#
# ON A WEEKDAY, because IEX also publishes weekend captures and those legitimately hold no
# trading: 2017-08-26 is 778 KB of session setup and 2019-03-30 carries 8,709 quote updates and
# 26,155 system events without a single trade. Counting those as failures would mean either
# living with a permanently red check or dropping the one that found a real twenty-day hole.
assert_query "no published weekday came back empty" "
    SELECT countIf(trades = 0 AND toDayOfWeek(date) <= 5) = 0 FROM \`$DB\`.iex_days FINAL"
assert_query "both feed versions are present" "
    SELECT uniqExact(version) >= 2 FROM \`$DB\`.iex_days FINAL"

# Prices and sizes. A US equity trades between a tenth of a cent and a few hundred thousand
# dollars a share - Berkshire Hathaway A is the ceiling and is real.
assert_query "prices are plausible for US equities" "
    SELECT min(price) > 0 AND max(price) < 1000000 AND median(price) BETWEEN 1 AND 1000
    FROM \`$DB\`.iex_trades WHERE date = (SELECT max(date) FROM \`$DB\`.iex_trades)"
assert_query "trade sizes are whole positive numbers of shares" "
    SELECT min(size) > 0 AND max(size) < 100000000
    FROM \`$DB\`.iex_trades WHERE date = (SELECT max(date) FROM \`$DB\`.iex_trades)"
# Decimal, not float: four implied decimals means every price is an exact multiple of 0.0001.
assert_query "prices are exact to four decimals" "
    SELECT countIf(toDecimal64(price * 10000, 0) != price * 10000) = 0
    FROM \`$DB\`.iex_trades WHERE date = (SELECT max(date) FROM \`$DB\`.iex_trades)"

# MARKET HOURS, CHECKED BY THE FLAG RATHER THAN THE CLOCK. The US regular session is 14:30-21:00
# UTC in winter and 13:30-20:00 in summer, so any assertion written against UTC hours is wrong
# for half the year. The feed flags extended-hours trades itself (bit 0x40), which is both
# correct and daylight-saving-proof.
#
# Measured on 2020-01-02: all 45 trades in the 08:00 ET hour flagged, all 61 in the 16:00 ET
# hour flagged, and not one of the 1,258,232 in the regular session.
assert_query "the extended-hours flag agrees with the clock" "
    SELECT countIf(bitAnd(flags, 64) = 0 AND (toHour(time) < 14 OR toHour(time) >= 21)) = 0
    FROM \`$DB\`.iex_trades
    WHERE date = (SELECT max(date) FROM \`$DB\`.iex_trades) AND toMonth(date) IN (12, 1, 2)"
assert_query "extended-hours trading is a small minority" "
    SELECT countIf(bitAnd(flags, 64) != 0) / count() < 0.1
    FROM \`$DB\`.iex_trades WHERE date = (SELECT max(date) FROM \`$DB\`.iex_trades)"
# The odd lot went from a curiosity to most of the tape; both ends of that must be visible.
assert_query "odd lots grew from a minority to a majority of trades" "
    WITH (SELECT countIf(bitAnd(flags, 32) != 0) / count() FROM \`$DB\`.iex_trades
          WHERE toYear(date) = 2017) AS then,
         (SELECT countIf(bitAnd(flags, 32) != 0) / count() FROM \`$DB\`.iex_trades
          WHERE toYear(date) = 2024) AS now
    SELECT now > then"

# The big index ETFs trade every single day the market is open. A day missing SPY is a day that
# did not parse properly rather than a day nobody traded.
assert_query "SPY trades on every loaded day" "
    WITH (SELECT count() FROM \`$DB\`.iex_days FINAL WHERE trades > 0) AS days,
         (SELECT uniqExact(date) FROM \`$DB\`.iex_trades WHERE symbol = 'SPY') AS spy_days
    SELECT spy_days >= days * 0.99"
# A ticker, plus the suffixes the Nasdaq Integrated symbology appends for corporate actions:
# + warrants, = when-issued, ^ when-distributed, # , * and $ for the rest. All of them are real
# and none are rare - 589 distinct symbols end in '+' across 829,074 trades - and leaving them
# out of this pattern failed the check on a handful of ordinary days: TRAD^, KRSP=, CELG^.
assert_query "symbols look like NMS tickers" "
    SELECT countIf(NOT match(symbol, '^[A-Z][A-Z0-9.+=^#*\$-]{0,7}\$')) = 0
    FROM (SELECT DISTINCT symbol FROM \`$DB\`.iex_trades
          WHERE date = (SELECT max(date) FROM \`$DB\`.iex_trades))"

# Events: the day's structure, and the one message type that must appear on every single day.
assert_query "the event kinds are the ones the feed defines" "
    SELECT countIf(kind NOT IN ('system_event', 'security_directory', 'trading_status',
        'operational_halt', 'short_sale_price_test', 'security_event', 'official_price',
        'trade_break', 'auction_information', 'retail_liquidity_indicator', 'unknown')) = 0
    FROM \`$DB\`.iex_events"
# An unknown type is not a failure - IEX adds messages - but it is something to look at, and it
# should not become common.
assert_query "unknown message types stay rare" "
    SELECT countIf(kind = 'unknown') / count() < 0.01 FROM \`$DB\`.iex_events"

assert_query "the history starts in December 2016 and reaches this week" "
    SELECT min(date) <= toDate('2016-12-13') AND max(date) >= today() - 7
    FROM \`$DB\`.iex_days FINAL"
assert_fresh iex_trades date '7 DAY'
monitor_finish
