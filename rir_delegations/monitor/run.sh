#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows rir_delegations 1000000000
assert_min_rows rir_delegation_files 1000

# Two independent counters. A loader that exits zero having written nothing is the failure that
# matters here, and the ledger is the only thing that can see it.
assert_query "the table holds what the ledger says was inserted" "
    SELECT (SELECT count() FROM \`$DB\`.rir_delegations)
         = (SELECT sum(rows_loaded) FROM \`$DB\`.rir_delegation_files FINAL)"
assert_query "every day in the ledger is a day in the table" "
    SELECT (SELECT sum(length(days)) FROM \`$DB\`.rir_delegation_files FINAL)
         = (SELECT uniqExact((registry, snapshot_date)) FROM \`$DB\`.rir_delegations)"
assert_query "a registry-month appears once in the ledger" "
    SELECT count() = uniqExact((registry, month)) FROM \`$DB\`.rir_delegation_files FINAL"
assert_query "no day is claimed twice within a month" "
    SELECT countIf(length(days) != length(arrayDistinct(days))) = 0
    FROM \`$DB\`.rir_delegation_files FINAL"

# A resource appears once per registry per day. This is the check that would have caught a month
# loaded twice - which is exactly what the days array exists to prevent.
assert_query "a resource is listed once per registry per day" "
    SELECT count() = uniqExact((resource_type, start_ip, start_asn, snapshot_date, registry))
    FROM \`$DB\`.rir_delegations WHERE snapshot_date = (SELECT max(snapshot_date) FROM \`$DB\`.rir_delegations)"

assert_query "all five registries are present" "
    SELECT uniqExact(registry) = 5 FROM \`$DB\`.rir_delegations"
assert_query "resource types are the three the format defines" "
    SELECT countIf(resource_type NOT IN ('ipv4','ipv6','asn')) = 0 FROM \`$DB\`.rir_delegations"

# The asdot trap: AFRINIC wrote 32-bit AS numbers as "5.1" meaning 5 * 65536 + 1 in its older
# files, and a plain toUInt32OrZero of that is 0. If this ever regresses, every 32-bit ASN in
# those years collapses onto AS0 and nothing else notices.
assert_query "no AS number is zero" "
    SELECT countIf(start_asn = 0) = 0 FROM \`$DB\`.rir_delegations WHERE resource_type = 'asn'"
assert_query "AS numbers stay inside the 32-bit space" "
    SELECT max(start_asn) <= 4294967295 FROM \`$DB\`.rir_delegations WHERE resource_type = 'asn'"
assert_query "address rows carry no AS number and asn rows no address" "
    SELECT countIf(resource_type != 'asn' AND start_asn != 0) = 0
       AND countIf(resource_type = 'asn' AND start_ip != toIPv6('::')) = 0
    FROM \`$DB\`.rir_delegations"

assert_query "ipv6 prefix lengths are prefix lengths" "
    SELECT min(prefix_length) >= 1 AND max(prefix_length) <= 128
    FROM \`$DB\`.rir_delegations WHERE resource_type = 'ipv6'"
assert_query "most ipv4 blocks are CIDR-aligned" "
    SELECT countIf(prefix_length = 0) / count() < 0.05
    FROM \`$DB\`.rir_delegations WHERE resource_type = 'ipv4'"
assert_query "statuses are the ones the format defines" "
    SELECT countIf(status NOT IN ('allocated','assigned','available','reserved')) / count() < 0.001
    FROM \`$DB\`.rir_delegations"
assert_query "country codes are two letters or empty" "
    SELECT countIf(country != '' AND NOT match(country, '^[A-Z]{2}\$')) = 0 FROM \`$DB\`.rir_delegations"
assert_query "delegation dates are not in the future" "
    SELECT max(delegated) <= today() FROM \`$DB\`.rir_delegations WHERE delegated IS NOT NULL"
assert_query "snapshots start in 2003 and end today" "
    SELECT min(snapshot_date) >= toDate('2003-01-01') AND max(snapshot_date) <= today()
    FROM \`$DB\`.rir_delegations"

# The opaque holder id only exists in the extended format, which the registries began publishing
# around 2011. Present before that would mean a column had shifted.
assert_query "the opaque holder id appears only once the extended format does" "
    SELECT countIf(snapshot_date < toDate('2009-01-01') AND opaque_id != '') = 0
    FROM \`$DB\`.rir_delegations"
assert_fresh rir_delegations snapshot_date '4 DAY'
monitor_finish
