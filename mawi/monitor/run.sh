#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows mawi_traces 16000
assert_min_rows mawi_protocols 500000
assert_min_rows mawi_files 500

assert_query "the tables hold what the ledger says was inserted" "
    SELECT (SELECT sum(rows_loaded) FROM \`$DB\`.mawi_files FINAL) = (
        (SELECT count() FROM \`$DB\`.mawi_traces) +
        (SELECT count() FROM \`$DB\`.mawi_protocols) +
        (SELECT count() FROM \`$DB\`.mawi_packet_sizes))"
assert_query "every trace in the ledger is a trace in the table" "
    SELECT (SELECT sum(traces) FROM \`$DB\`.mawi_files FINAL) = (SELECT count() FROM \`$DB\`.mawi_traces)"
assert_query "a samplepoint-month appears once in the ledger" "
    SELECT count() = uniqExact((samplepoint, month)) FROM \`$DB\`.mawi_files FINAL"
assert_query "a trace is loaded once" "
    SELECT count() = uniqExact((samplepoint, trace_id)) FROM \`$DB\`.mawi_traces"

# The names in the protocol tree repeat across branches - dns and https under both tcp and udp,
# and again under tcp6 and udp6. Without the parent column those ten rows collapse to four and
# every per-protocol total is silently wrong.
assert_query "repeated protocol names are separated by their parent" "
    SELECT count() = uniqExact((protocol, parent, depth)) FROM \`$DB\`.mawi_protocols
    WHERE trace_id = (SELECT max(trace_id) FROM \`$DB\`.mawi_traces) "
assert_query "every trace has a total row at 100 percent" "
    SELECT countIf(abs(bytes_pct - 100) > 0.01) = 0 FROM \`$DB\`.mawi_protocols WHERE protocol = 'total'"
assert_query "every trace has a protocol breakdown" "
    SELECT countIf(p.protocol = '') = 0 FROM \`$DB\`.mawi_traces AS t
    LEFT JOIN (SELECT DISTINCT samplepoint, trace_id, 'total' AS protocol FROM \`$DB\`.mawi_protocols
               WHERE protocol = 'total') AS p
    ON t.samplepoint = p.samplepoint AND t.trace_id = p.trace_id"
assert_query "percentages are percentages" "
    SELECT min(bytes_pct) >= 0 AND max(bytes_pct) <= 100.01
       AND min(packets_pct) >= 0 AND max(packets_pct) <= 100.01 FROM \`$DB\`.mawi_protocols"
assert_query "a child never exceeds its parent" "
    SELECT countIf(c.bytes > p.bytes * 1.0001) = 0
    FROM \`$DB\`.mawi_protocols AS c
    INNER JOIN \`$DB\`.mawi_protocols AS p
      ON c.samplepoint = p.samplepoint AND c.trace_id = p.trace_id
     AND c.parent = p.protocol AND c.depth = p.depth + 1
    WHERE c.trace_id = (SELECT max(trace_id) FROM \`$DB\`.mawi_traces)"

# %i, not %M: in ClickHouse's formatDateTime %M is the month *name*, so the obvious spelling of
# this check renders '1999022319February' and fails on every row for a reason that has nothing to
# do with the data.
assert_query "trace ids and start times agree" "
    SELECT countIf(formatDateTime(start_time, '%Y%m%d%H%i') != trace_id) = 0 FROM \`$DB\`.mawi_traces"
assert_query "traces run from 1999 to today" "
    SELECT min(start_time) >= toDateTime('1999-01-01 00:00:00') AND max(start_time) <= now()
    FROM \`$DB\`.mawi_traces"
# Every trace has packets. Not every one has a rate: WIDE's own page for the 0.95-second trace
# A/199902231911 says "AvgRate: 0.00bps", so a zero there is the source's value and not a parse
# failure. It stays a check because a *lot* of zeroes would mean the rate unit had stopped parsing
# again - which it did twice, for Kbps and for the KB captured volume.
assert_query "every trace has packets, and zero rates stay vanishingly rare" "
    SELECT min(packets) > 0 AND countIf(avg_rate_mbps = 0) / count() < 0.001
    FROM \`$DB\`.mawi_traces"
# The link got faster by two and a half orders of magnitude over the archive. If it ever reads as
# flat, the rate column has stopped parsing.
assert_query "the link is faster now than it was in 1999" "
    SELECT (SELECT max(avg_rate_mbps) FROM \`$DB\`.mawi_traces WHERE start_time >= toDateTime('2020-01-01 00:00:00'))
         > (SELECT max(avg_rate_mbps) FROM \`$DB\`.mawi_traces WHERE start_time < toDateTime('2003-01-01 00:00:00')) * 10"
assert_query "packet size buckets are the right way round" "
    SELECT countIf(size_max < size_min) = 0 FROM \`$DB\`.mawi_packet_sizes"
monitor_finish
