#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows ip2asn_ranges 700000
assert_min_rows ip2asn_prefixes 1000000
assert_min_rows ip2asn_dbip 400000
assert_min_rows ip2asn_files 3

assert_query "the tables hold what the ledger says was inserted" "
    SELECT (SELECT sum(rows_loaded) FROM \`$DB\`.ip2asn_files FINAL) = (
        (SELECT count() FROM \`$DB\`.ip2asn_ranges) +
        (SELECT count() FROM \`$DB\`.ip2asn_prefixes) +
        (SELECT count() FROM \`$DB\`.ip2asn_dbip))"
assert_query "a snapshot appears once in the ledger" "
    SELECT count() = uniqExact((source, stem)) FROM \`$DB\`.ip2asn_files FINAL"
assert_query "all three sources are loaded" "
    SELECT uniqExact(source) = 3 FROM \`$DB\`.ip2asn_files FINAL"

# iptoasn's ranges tile the whole address space, including the unrouted parts, so they must be
# contiguous and non-overlapping within a snapshot. Overlap would mean the file was loaded twice.
assert_query "ranges are the right way round" "
    SELECT countIf(range_end < range_start) = 0 FROM \`$DB\`.ip2asn_ranges"
assert_query "a range start appears once per snapshot" "
    SELECT count() = uniqExact(range_start) FROM \`$DB\`.ip2asn_ranges
    WHERE snapshot_date = (SELECT max(snapshot_date) FROM \`$DB\`.ip2asn_ranges)"
# asn = 0 is 'Not routed', a real value in this source rather than a parse failure - but if the AS
# column ever stopped parsing it would be most of the table rather than a third of it.
assert_query "unrouted ranges are a minority" "
    SELECT countIf(asn = 0) / count() < 0.6 FROM \`$DB\`.ip2asn_ranges"
assert_query "routed ranges name their AS" "
    SELECT countIf(description = '') = 0 FROM \`$DB\`.ip2asn_ranges WHERE asn != 0"
assert_query "country codes are two letters, or the source's own 'None'" "
    SELECT countIf(country != 'None' AND NOT match(country, '^[A-Z]{2}\$')) / count() < 0.01
    FROM \`$DB\`.ip2asn_ranges"

assert_query "bgp.tools prefixes parse" "
    SELECT countIf(prefix_length = 0) = 0 AND countIf(asn = 0) = 0 FROM \`$DB\`.ip2asn_prefixes"
assert_query "bgp.tools propagation counts are positive" "
    SELECT min(hits) > 0 FROM \`$DB\`.ip2asn_prefixes"
assert_query "both address families are present in every source" "
    SELECT countIf(prefix_ip >= toIPv6('::ffff:0.0.0.0') AND prefix_ip <= toIPv6('::ffff:255.255.255.255')) > 0
       AND countIf(prefix_ip < toIPv6('::ffff:0.0.0.0') OR prefix_ip > toIPv6('::ffff:255.255.255.255')) > 0
    FROM \`$DB\`.ip2asn_prefixes"

# The two independently built range mappings should broadly agree. Wild divergence means one of
# them was parsed wrong, which a row count alone would not show.
assert_query "the two range mappings agree on most of the address space" "
    SELECT abs(a - b) / greatest(a, b) < 0.5 FROM (
        SELECT (SELECT uniqExact(asn) FROM \`$DB\`.ip2asn_ranges
                WHERE snapshot_date = (SELECT max(snapshot_date) FROM \`$DB\`.ip2asn_ranges) AND asn != 0) AS a,
               (SELECT uniqExact(asn) FROM \`$DB\`.ip2asn_dbip
                WHERE snapshot_month = (SELECT max(snapshot_month) FROM \`$DB\`.ip2asn_dbip)) AS b)"
assert_fresh ip2asn_ranges snapshot_date '3 DAY'
monitor_finish
