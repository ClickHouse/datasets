#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

T="\`$DB\`.certificate_transparency"
L="\`$DB\`.certificate_transparency_loads"

assert_query "loaded up to three hours ago or less" \
    "SELECT max(to) >= now() - INTERVAL 3 HOUR FROM $L WHERE kind = 'update'"
assert_query "the update windows follow each other without a gap" "
    SELECT countIf(prev != toDateTime(0, 'UTC') AND prev != from) = 0
    FROM (SELECT from, lagInFrame(to, 1, toDateTime(0, 'UTC')) OVER (ORDER BY from ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS prev
          FROM $L FINAL WHERE kind = 'update')"
# 14 to 21 million entries an hour in the autumn of 2026.
assert_query "over 4 million entries an hour in the newest 24 hours of windows" \
    "SELECT sum(entries) / sum(to - from) * 3600 > 4000000 FROM $L FINAL WHERE kind = 'update' AND from > (SELECT max(to) FROM $L WHERE kind = 'update') - INTERVAL 1 DAY"
assert_query "the table holds at least the entries of the ledger" \
    "SELECT (SELECT count() FROM $T) >= (SELECT sum(entries) FROM $L FINAL) * 0.999"
assert_query "at least 60 logs, with tree heads read in the last three hours" \
    "SELECT countIf(checked_at > now() - INTERVAL 3 HOUR) >= 60 FROM \`$DB\`.certificate_transparency_logs FINAL"
assert_min_rows certificate_transparency_issuers 11000

# One day: every log's indexes in it, against the span they cover. A log hands out its indexes in order
# of time, so a hole of any size inside the span is entries that were lost on the way here or that the
# crawler never read. The day is a week old, to let the crawler finish it.
assert_query "no log has a hole of over 1% in its entries of a week ago" "
    SELECT countIf(have < span * 0.99) = 0 FROM (
        SELECT provider, uniq(log_id) AS have, quantileExact(0.999)(log_id) - quantileExact(0.001)(log_id) AS span
        FROM $T WHERE timestamp >= toStartOfHour(now() - INTERVAL 7 DAY) AND timestamp < toStartOfHour(now() - INTERVAL 7 DAY) + INTERVAL 1 HOUR
        GROUP BY provider HAVING count() > 100000)"
if [ -n "$(state_get populated)" ]; then
    # The source had 75.7 billion rows on 2026-12-31, entries read twice included.
    assert_min_rows certificate_transparency 65000000000
    assert_query "the history begins in April 2024" "SELECT min(from) < '2024-05-01' FROM $L WHERE kind = 'history'"
    assert_query "the certificates of clickhouse.com are found by name" "
        SELECT count() > 100 FROM \`$DB\`.certificate_transparency_domains
        WHERE domain_reversed = 'com.clickhouse' OR startsWith(domain_reversed, 'com.clickhouse.')"
fi
monitor_finish
