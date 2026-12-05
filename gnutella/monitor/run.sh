#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# A frozen 2004 trace, archived in 2007 (byte sizes checked at download), so every count is exact.
t() { echo "\`$DB\`.gnutella_$1"; }
assert_query "events: 81,602,977 rows" "SELECT count() = 81602977 FROM $(t events)"
assert_query "events by type" "
    SELECT groupArray((type, c)) = [('CLOSE', 1661685), ('CONNECT', 1663136), ('HIT', 14919979),
                                    ('PING', 22198211), ('PONG', 17732745), ('QUERY', 23427221)]
    FROM (SELECT type, count() AS c FROM $(t events) GROUP BY type ORDER BY type)"
assert_query "malformed lines: 903 rows" "SELECT count() = 903 FROM $(t malformed_lines)"
assert_query "ip countries: 3,840,053 rows" "SELECT count() = 3840053 FROM $(t ip_countries)"
assert_query "traces: 37 days, one of them whole" "SELECT count() = 37 AND countIf(complete) = 1 FROM $(t traces)"
assert_query "every file starts at 10:05 UTC" "SELECT countIf(formatDateTime(first_event, '%H:%i') != '10:05') = 0 FROM $(t traces)"
assert_unique gnutella_ip_countries ip
assert_unique gnutella_traces trace

# The loader's own invariant, re-checked: every complete line of every day is an event or a
# malformed line, and nothing else.
assert_query "events + malformed lines = the complete lines of each day" "
    SELECT countIf(t.lines != ifNull(e.c, 0) + ifNull(m.c, 0)) = 0 AND sum(t.lines) = 81603880
    FROM $(t traces) AS t
    LEFT JOIN (SELECT trace, count() AS c FROM $(t events) GROUP BY trace) AS e ON e.trace = t.trace
    LEFT JOIN (SELECT trace, count() AS c FROM $(t malformed_lines) GROUP BY trace) AS m ON m.trace = t.trace
    SETTINGS join_use_nulls = 1"
# multiSearchAny, not a regular expression: the lines hold raw non-UTF-8 bytes.
assert_query "every malformed line is a query hit with another event in its SHA1 field" "
    SELECT countIf(NOT (startsWith(substring(line, 12), 'HIT ') AND multiSearchAny(line,
        [' SHA1:HIT 1', ' SHA1:PING 1', ' SHA1:PONG 1', ' SHA1:QUERY 1', ' SHA1:CONNECT 1', ' SHA1:CLOSE 1']))) = 0
    FROM $(t malformed_lines)"

# A time that did not parse would be at the epoch; each file starts at 10:05 UTC on its day.
assert_query "event times are inside their day's file" "
    SELECT countIf(time < t.first_event OR time > t.last_event OR time < trace OR time >= trace + 1) = 0
    FROM $(t events) AS e INNER JOIN $(t traces) AS t USING trace"
assert_query "the traces run from 17 March to 23 April 2004, without 20 April" "
    SELECT min(trace) = '2004-03-17' AND max(trace) = '2004-04-23' AND countIf(trace = '2004-04-20') = 0
    FROM $(t traces)"
assert_query "query hits carry 26,892,833 results, never more than they say" "
    SELECT sum(length(hits)) = 26892833 AND countIf(length(hits) > results) = 0
       AND countIf(length(hits) < results) = 1118
    FROM $(t events) WHERE type = 'HIT'"
assert_query "messages have a header and connection events do not" "
    SELECT countIf((type IN ('PING', 'PONG', 'QUERY', 'HIT')) != (guid IS NOT NULL AND con IS NOT NULL)) = 0
    FROM $(t events)"
assert_query "PING and QUERY originators equal the neighbour, as the readme says" "
    SELECT countIf(ip != con) = 0 FROM $(t events) WHERE type IN ('PING', 'QUERY')"
assert_query "9,983,353 queries are the measurement peer's own re-issues" "
    SELECT count() = 9983353 FROM $(t events) WHERE type = 'QUERY' AND ip = toIPv4('129.217.16.87')"

monitor_finish
