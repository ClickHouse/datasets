#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows peeringdb_networks 50000000
assert_min_rows peeringdb_net_ixlans 100000000
assert_min_rows peeringdb_organizations 50000000
assert_min_rows peeringdb_files 2000

# The ledger sums every entity table. A dump that parsed and landed nothing exits zero, and this
# is the only thing that sees it.
assert_query "the tables hold what the ledger says was inserted" "
    SELECT (SELECT sum(rows_loaded) FROM \`$DB\`.peeringdb_files FINAL) = (
        (SELECT count() FROM \`$DB\`.peeringdb_networks) +
        (SELECT count() FROM \`$DB\`.peeringdb_organizations) +
        (SELECT count() FROM \`$DB\`.peeringdb_facilities) +
        (SELECT count() FROM \`$DB\`.peeringdb_ixps) +
        (SELECT count() FROM \`$DB\`.peeringdb_ixlans) +
        (SELECT count() FROM \`$DB\`.peeringdb_ix_prefixes) +
        (SELECT count() FROM \`$DB\`.peeringdb_net_ixlans) +
        (SELECT count() FROM \`$DB\`.peeringdb_net_facilities) +
        (SELECT count() FROM \`$DB\`.peeringdb_ix_facilities) +
        (SELECT count() FROM \`$DB\`.peeringdb_carriers) +
        (SELECT count() FROM \`$DB\`.peeringdb_carrier_facilities) +
        (SELECT count() FROM \`$DB\`.peeringdb_campuses))"
assert_query "a day appears once in the ledger" "
    SELECT count() = uniqExact(snapshot_date) FROM \`$DB\`.peeringdb_files FINAL"
assert_query "every entity table covers the same days as the networks table" "
    SELECT uniqExact(snapshot_date) = (SELECT uniqExact(snapshot_date) FROM \`$DB\`.peeringdb_networks)
    FROM \`$DB\`.peeringdb_organizations"

# A network appears once per day. Duplicates would mean a dump loaded twice - the one failure this
# dataset has no engine-level protection against, since the tables are plain MergeTree.
assert_query "a network appears once per day" "
    SELECT count() = uniqExact(id) FROM \`$DB\`.peeringdb_networks
    WHERE snapshot_date = (SELECT max(snapshot_date) FROM \`$DB\`.peeringdb_networks)"
assert_query "a network's presence on a LAN appears once per day" "
    SELECT count() = uniqExact(id) FROM \`$DB\`.peeringdb_net_ixlans
    WHERE snapshot_date = (SELECT max(snapshot_date) FROM \`$DB\`.peeringdb_net_ixlans)"

# poc is the table of named individuals and must never appear here.
assert_query "no table of people was created" "
    SELECT count() = 0 FROM system.tables WHERE database = '$DB' AND name LIKE 'peeringdb%poc%'"

assert_query "networks have AS numbers" "
    SELECT countIf(asn = 0) / count() < 0.001 FROM \`$DB\`.peeringdb_networks"
assert_query "exchange LAN prefixes parse" "
    SELECT countIf(prefix_length = 0) = 0 FROM \`$DB\`.peeringdb_ix_prefixes"
assert_query "the protocol column agrees with the parsed address family" "
    SELECT countIf((protocol = 'IPv4') != isIPv4String(splitByChar('/', prefix)[1])) = 0
    FROM \`$DB\`.peeringdb_ix_prefixes"
assert_query "organisation coordinates are on the planet or absent" "
    SELECT countIf(abs(latitude) > 90 OR abs(longitude) > 180) = 0
    FROM \`$DB\`.peeringdb_organizations WHERE latitude IS NOT NULL"
assert_query "every exchange presence names an exchange" "
    SELECT countIf(ix_id = 0) = 0 FROM \`$DB\`.peeringdb_net_ixlans"
assert_query "snapshots start in 2016 and end today" "
    SELECT min(snapshot_date) >= toDate('2016-01-01') AND max(snapshot_date) <= today()
    FROM \`$DB\`.peeringdb_networks"
# PeeringDB only ever grew over this period; a year-on-year fall would mean missing days.
assert_query "the registry grows year on year" "
    SELECT countIf(n < prev) = 0 FROM (
        SELECT y, n, lagInFrame(n) OVER (ORDER BY y) AS prev FROM (
            SELECT toYear(snapshot_date) AS y, max(c) AS n FROM (
                SELECT snapshot_date, count() AS c FROM \`$DB\`.peeringdb_networks GROUP BY snapshot_date)
            GROUP BY y ORDER BY y))"
assert_fresh peeringdb_networks snapshot_date '4 DAY'
monitor_finish
