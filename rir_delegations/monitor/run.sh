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
# Three days in twenty-three years are published empty: afrinic 2005-12-14 is a zero-byte file,
# afrinic 2010-06-05 has the header and the summary lines (claiming 2,293 records) but none of the
# records, and apnic 2004-04-29 is an empty gzip stream. The ledger records them as seen so the
# loader does not re-fetch them every morning forever, and they contribute no rows - so the table
# may have slightly *fewer* registry-days than the ledger. More would be the real failure: a day
# in the table that no ledger row accounts for means a load nothing is tracking.
assert_query "every day in the table is a day in the ledger, bar the empty files" "
    WITH (SELECT sum(length(days)) FROM \`$DB\`.rir_delegation_files FINAL) AS ledger_days,
         (SELECT uniqExact((registry, snapshot_date)) FROM \`$DB\`.rir_delegations) AS table_days
    SELECT table_days <= ledger_days AND ledger_days - table_days <= 10"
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
#
# Scoped to delegations, because AS0 does legitimately appear: AFRINIC lists it as a reserved
# record ("afrinic|ZZ|asn|0|1||reserved|") in 304 daily files, which is correct - AS0 is reserved
# by RFC 7607 and the file says so. A *delegated* AS0 is the regression.
assert_query "no delegated AS number is zero" "
    SELECT countIf(start_asn = 0) = 0 FROM \`$DB\`.rir_delegations
    WHERE resource_type = 'asn' AND status IN ('allocated', 'assigned')"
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
# Not zero, because APNIC published a handful of malformed ones and we keep files as published:
# "apnic|91|asn|9834|..." in 2006-2007, "apnic|11|asn|..." in 2008, and four rows in March 2007
# whose country field is a single non-UTF-8 byte. 440 rows of three billion, all in snapshots from
# 2005-2008, so the count is frozen - a cap, not a fraction, so a new one shows up.
assert_query "country codes are two letters or empty, bar APNIC's old typos" "
    SELECT countIf(country != '' AND NOT match(country, '^[A-Z]{2}\$')) <= 1000
    FROM \`$DB\`.rir_delegations"
# This is the check that caught the DateTime32 saturation: APNIC's "22070816" typo arrived as
# 2106-02-07 on 59 days of 2016. See rir_select - a date that does not round-trip is NULL now.
assert_query "delegation dates are not in the future" "
    SELECT max(delegated) <= today() FROM \`$DB\`.rir_delegations WHERE delegated IS NOT NULL"
assert_query "snapshots start in 2003 and end today" "
    SELECT min(snapshot_date) >= toDate('2003-01-01') AND max(snapshot_date) <= today()
    FROM \`$DB\`.rir_delegations"

# The opaque holder id only exists in the extended format. APNIC published the first one on
# 2008-02-14 and the others followed over the next three years; present before that date would
# mean a column had shifted and every holder id after it is one field off.
assert_query "the opaque holder id appears only once the extended format does" "
    SELECT countIf(snapshot_date < toDate('2008-02-14') AND opaque_id != '') = 0
    FROM \`$DB\`.rir_delegations"
assert_fresh rir_delegations snapshot_date '4 DAY'
monitor_finish
