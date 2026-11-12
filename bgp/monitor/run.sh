#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows bgp_ribs 1000000000
# bgp_updates is mid-backfill and will be for weeks. populate does the RIBs first and then the
# updates, oldest day first, and the RIBs alone are 1.7 trillion rows - so the updates table
# fills last. Asserting its finished size turns a progress report into a daily failure; what
# matters while it runs is that the daily update is still landing, which assert_fresh covers
# below, and that nothing has gone backwards.
assert_min_rows bgp_updates 100000000
assert_min_rows bgp_files 1000
assert_min_rows bgp_collectors 40

# bgp_ribs is 1.7 trillion rows, and the row-level invariants below used to be written against
# all of it. That is not a thorough check, it is an outage: on 2026-11-06 this monitor ran for
# fourteen hours, reached 173 GB in one bash variable, was killed by the kernel, and took the
# wikistat backfill's insert client with it when the writer ran out of memory. Three nightly
# sweeps recorded nothing at all because the sweep never got past this dataset.
#
# The invariants are structural - a decoder either puts the origin at the end of the path or it
# does not - so they are checked over a window instead. The window is measured from the newest
# snapshot in the table rather than from now(), so a monitor still works while the loader is
# behind. snapshot_time is third in the sort key and a part is one collector-day, so the part
# min/max prunes this to a few hundred million rows: 19 seconds against 334 million, where the
# unbounded form never finished.
RECENT="snapshot_time >= (SELECT max(snapshot_time) FROM \`$DB\`.bgp_ribs) - INTERVAL 3 DAY"

# Two independent counters per kind. The failure that matters is a day that decoded to nothing and
# exited zero - which is exactly what happened when bgpdump was handed more than one file at a
# time and answered with its usage message.
assert_query "the rib table holds what the ledger says was inserted" "
    SELECT (SELECT count() FROM \`$DB\`.bgp_ribs)
         = (SELECT sum(rows_loaded) FROM \`$DB\`.bgp_files FINAL WHERE kind = 'ribs')"
assert_query "the update table holds what the ledger says was inserted" "
    SELECT (SELECT count() FROM \`$DB\`.bgp_updates)
         = (SELECT sum(rows_loaded) FROM \`$DB\`.bgp_files FINAL WHERE kind = 'updates')"
assert_query "a collector-day is loaded once" "
    SELECT count() = uniqExact((kind, collector, day)) FROM \`$DB\`.bgp_files FINAL"
assert_query "a day with files loaded rows" "
    SELECT countIf(files > 0 AND rows_loaded = 0) = 0 FROM \`$DB\`.bgp_files FINAL"

# Decoding at the wrong offsets, or losing the AS_SET braces, shows up here before it shows up
# anywhere a reader would notice.
assert_query "every announced route has a path and an origin" "
    SELECT countIf(empty(as_path)) = 0 AND countIf(origin_asn = 0) = 0
    FROM \`$DB\`.bgp_ribs WHERE $RECENT"
assert_query "origin_asn is the last element of the path" "
    SELECT countIf(origin_asn != as_path[-1]) = 0 FROM \`$DB\`.bgp_ribs WHERE $RECENT"
assert_query "withdrawals carry nothing but the prefix" "
    SELECT countIf(kind = 'W' AND (notEmpty(as_path) OR origin_asn != 0 OR notEmpty(communities))) = 0
    FROM \`$DB\`.bgp_updates"
assert_query "announcements carry a path" "
    SELECT countIf(kind = 'A' AND empty(as_path)) / countIf(kind = 'A') < 0.001
    FROM \`$DB\`.bgp_updates"
assert_query "both record kinds are present" "
    SELECT uniqExact(kind) = 2 FROM \`$DB\`.bgp_updates"

assert_query "prefix lengths are legal in their own family" "
    SELECT countIf(isIPv4Mapped AND prefix_length > 32) = 0 AND countIf(prefix_length > 128) = 0
    FROM (SELECT prefix_length, prefix_ip < toIPv6('::1:0:0:0') AND prefix_ip >= toIPv6('::ffff:0.0.0.0') AS isIPv4Mapped
          FROM \`$DB\`.bgp_ribs WHERE $RECENT)"
# This check used to read `max(origin_asn) <= 4294967295`, which is the bug that took the
# machine down rather than a check at all. Both columns are UInt32, so the comparison is a
# tautology; the optimiser folds it to a constant, the fold removes the only aggregate, and
# what is left returns one row per row of the table instead of one row. assert_query captures
# that into a shell variable - 1.7 trillion lines of "1", 173 GB of bash, and the kernel.
#
# EXPLAIN SYNTAX does not show it: the fold happens after that stage, so the aggregate is still
# in the printed query. The way to see it is to count the rows the thing actually returns.
#
# What is worth asserting is the opposite of the old intent: that four-byte AS numbers are
# present at all. A decoder that lost 32-bit AS support would truncate every one of them into
# the 16-bit space and no other check here would notice.
assert_query "four-byte AS numbers survive the decode" "
    SELECT countIf(origin_asn > 65535) > 0 AND countIf(peer_asn > 65535) > 0
    FROM \`$DB\`.bgp_ribs WHERE $RECENT"
assert_query "the origin protocol is one of the three BGP defines" "
    SELECT countIf(origin_protocol NOT IN ('IGP','EGP','INCOMPLETE')) = 0
    FROM \`$DB\`.bgp_ribs WHERE $RECENT"
assert_query "snapshot times match the day they were filed under" "
    SELECT countIf(toDate(r.snapshot_time) != f.day) = 0 FROM (
        SELECT collector, snapshot_time FROM \`$DB\`.bgp_ribs WHERE $RECENT) AS r
    INNER JOIN (SELECT collector, day FROM \`$DB\`.bgp_files FINAL WHERE kind = 'ribs') AS f
    ON r.collector = f.collector AND toDate(r.snapshot_time) = f.day"
# Free: min and max of a sort-key column are answered from the part index, 0.04 s over all
# 1.7 trillion rows, so this one still covers the whole archive.
assert_query "the archive's own era is respected" "
    SELECT min(snapshot_time) >= toDateTime('1999-01-01 00:00:00')
       AND max(snapshot_time) <= now() + INTERVAL 1 DAY FROM \`$DB\`.bgp_ribs"

# A collector's RIB should look like a routing table: a million-ish prefixes today, seen from more
# than one peer. One peer would mean the collector lost its sessions, which is a real event, but
# all of them at once would mean the decode is dropping records.
assert_query "recent snapshots see the prefix count a routing table has" "
    SELECT countIf(n < 500000) = 0 FROM (
        SELECT collector, toDate(snapshot_time) AS d, uniqExact((prefix_ip, prefix_length)) AS n
        FROM \`$DB\`.bgp_ribs
        WHERE $RECENT AND collector IN ('route-views2', 'rrc00')
        GROUP BY collector, d)"
assert_query "collectors are known to both projects" "
    SELECT uniqExact(project) = 2 FROM \`$DB\`.bgp_collectors FINAL"
monitor_finish
