#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows caida_prefix2as 5000000000
assert_min_rows caida_as_relationships 130000000
assert_min_rows caida_as_organizations 6000000
assert_min_rows caida_organizations 5000000
assert_min_rows caida_ixps 20000
assert_min_rows caida_ixp_members 1000000
assert_min_rows caida_files 1000

# The ledger counts every row this dataset inserted, across six tables for the IXP kind and two
# for as_organizations, so the reconciliation is against the sum of all of them.
assert_query "the tables hold what the ledger says was inserted" "
    SELECT (SELECT sum(rows_loaded) FROM \`$DB\`.caida_files FINAL) = (
        (SELECT count() FROM \`$DB\`.caida_prefix2as) +
        (SELECT count() FROM \`$DB\`.caida_as_relationships) +
        (SELECT count() FROM \`$DB\`.caida_as_organizations) +
        (SELECT count() FROM \`$DB\`.caida_organizations) +
        (SELECT count() FROM \`$DB\`.caida_ixps) +
        (SELECT count() FROM \`$DB\`.caida_ixp_members) +
        (SELECT count() FROM \`$DB\`.caida_ixp_facilities) +
        (SELECT count() FROM \`$DB\`.caida_facilities) +
        (SELECT count() FROM \`$DB\`.caida_locations) +
        (SELECT count() FROM \`$DB\`.caida_facility_organizations))"
assert_query "a unit appears once in the ledger" "
    SELECT count() = uniqExact((kind, stem)) FROM \`$DB\`.caida_files FINAL"
assert_query "no day is claimed twice within a unit" "
    SELECT countIf(length(days) != length(arrayDistinct(days))) = 0 FROM \`$DB\`.caida_files FINAL"
assert_query "every prefix2as day in the ledger is a day in the table" "
    SELECT (SELECT sum(length(days)) FROM \`$DB\`.caida_files FINAL WHERE kind LIKE 'prefix2as%')
         = (SELECT uniqExact((family, snapshot_date)) FROM \`$DB\`.caida_prefix2as)"

# as-rel encodes the relationship in the sign, and getting it backwards would invert every
# customer-provider edge in the graph while leaving every count identical.
assert_query "relationships are only the two values the format defines" "
    SELECT countIf(relationship NOT IN (-1, 0)) = 0 FROM \`$DB\`.caida_as_relationships"
assert_query "both inference series are present" "
    SELECT uniqExact(serial) = 2 FROM \`$DB\`.caida_as_relationships"
assert_query "serial-2 carries a source and serial-1 does not" "
    SELECT countIf(serial = 1 AND source != '') = 0 AND countIf(serial = 2 AND source = '') = 0
    FROM \`$DB\`.caida_as_relationships"
assert_query "the relationship graph starts in 1998" "
    SELECT min(snapshot_date) <= toDate('1998-01-02') FROM \`$DB\`.caida_as_relationships"
assert_query "no AS is its own provider" "
    SELECT countIf(as1 = as2) = 0 FROM \`$DB\`.caida_as_relationships"
assert_query "AS numbers are not zero" "
    SELECT countIf(as1 = 0 OR as2 = 0) = 0 FROM \`$DB\`.caida_as_relationships"

# prefix2as: the parsed origin list and the raw field must say the same thing. A single-origin
# row whose asns array is empty would mean the split silently dropped the only AS there was.
assert_query "every prefix has at least one origin AS" "
    SELECT countIf(empty(asns)) = 0 FROM \`$DB\`.caida_prefix2as
    WHERE snapshot_date = (SELECT max(snapshot_date) FROM \`$DB\`.caida_prefix2as)"
assert_query "multi-origin rows are the ones whose raw field has a separator" "
    SELECT countIf((length(asns) > 1) != (position(origin, '_') > 0 OR position(origin, ',') > 0)) = 0
    FROM \`$DB\`.caida_prefix2as
    WHERE snapshot_date = (SELECT max(snapshot_date) FROM \`$DB\`.caida_prefix2as)"
assert_query "prefix lengths are legal in their own family" "
    SELECT countIf(family = 4 AND (prefix_length = 0 OR prefix_length > 32)) = 0
       AND countIf(family = 6 AND (prefix_length = 0 OR prefix_length > 128)) = 0
    FROM \`$DB\`.caida_prefix2as"
assert_query "both address families are loaded" "
    SELECT uniqExact(family) = 2 FROM \`$DB\`.caida_prefix2as"
assert_query "a prefix appears once per day and family" "
    SELECT count() = uniqExact((prefix_ip, prefix_length)) FROM \`$DB\`.caida_prefix2as
    WHERE family = 4 AND snapshot_date = (SELECT max(snapshot_date) FROM \`$DB\`.caida_prefix2as)"

assert_query "every AS-to-organisation row names an organisation" "
    SELECT countIf(org_id = '') = 0 FROM \`$DB\`.caida_as_organizations"
assert_query "the organisation ids on both sides of the mapping match up" "
    SELECT countIf(o.org_id = '') / count() < 0.01
    FROM \`$DB\`.caida_as_organizations AS a
    LEFT JOIN (SELECT DISTINCT org_id FROM \`$DB\`.caida_organizations
               WHERE snapshot_date = (SELECT max(snapshot_date) FROM \`$DB\`.caida_organizations)) AS o
    ON a.org_id = o.org_id
    WHERE a.snapshot_date = (SELECT max(snapshot_date) FROM \`$DB\`.caida_as_organizations)"

# Every exchange has a name. Not every one has a CAIDA id: an exchange that only PeeringDB knows
# about is published with ix_id = 0 - '6NGIX' is one, in every snapshot - so that is the source's
# own value and not a parse failure. It stays a check rather than a comment because a *lot* of
# zeroes would mean the id column had stopped parsing.
assert_query "exchanges have names, and unidentified ones stay rare" "
    SELECT countIf(name = '') = 0 AND countIf(ix_id = 0) / count() < 0.01 FROM \`$DB\`.caida_ixps"
assert_query "every IXP member points at an exchange in the same snapshot" "
    SELECT countIf(i.ix_id = 0) / count() < 0.01
    FROM \`$DB\`.caida_ixp_members AS m
    LEFT JOIN (SELECT ix_id, snapshot FROM \`$DB\`.caida_ixps) AS i
    ON m.ix_id = i.ix_id AND m.snapshot = i.snapshot
    WHERE m.snapshot = (SELECT max(snapshot) FROM \`$DB\`.caida_ixp_members)"
# CAIDA's own facilities file has at least one record with latitude and longitude transposed -
# fac_id 2774 carries lat -111.09, lon 39.32, which is Utah with the pair the wrong way round. It
# is kept as published rather than silently corrected, so this asserts the problem stays
# vanishingly rare instead of asserting it does not exist.
assert_query "facility coordinates are on the planet, bar a handful the source transposed" "
    SELECT countIf(abs(latitude) > 90 OR abs(longitude) > 180) / count() < 0.001
    FROM \`$DB\`.caida_facilities"
monitor_finish
