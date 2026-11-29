#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# The digest: 304,632 sites in the 2022-08 mrds.csv. MRDS is no longer maintained, so a different
# count means the file changed or the read was short - either way, worth a look.
assert_query "usgs_mrds has the 304,632 sites of mrds.csv" "SELECT count() = 304632 FROM \`$DB\`.usgs_mrds"
assert_unique usgs_mrds dep_id "dep_id is unique in the digest"
assert_query "almost every site has a position" "
    SELECT countIf(latitude IS NULL) < 100 AND countIf(abs(latitude) > 90 OR abs(longitude) > 180) = 0
    FROM \`$DB\`.usgs_mrds"
assert_query "commodities were split into lists" "
    SELECT countIf(length(commod1) > 0) / count() > 0.9 AND countIf(has(commod1, 'Gold')) > 30000
    FROM \`$DB\`.usgs_mrds"

# Every source the loader knows, each with every download it lists. The ledger counts rows as
# the parser read them; the tables count what the server kept.
assert_query "all 22 sources are in the ledger" "
    SELECT uniqExact(source) = 22 FROM \`$DB\`.usgs_mrdata_sources"
assert_query "USMIN topo has one download per state (50 or more)" "
    SELECT countIf(source = 'usmin_topo') >= 50 FROM \`$DB\`.usgs_mrdata_sources"
assert_query "the records table holds what the parser read, source by source" "
    SELECT count() = 0 FROM (
        SELECT source, sum(rows) AS l FROM \`$DB\`.usgs_mrdata_sources WHERE source != 'mrds_csv' GROUP BY source) AS a
    FULL OUTER JOIN (SELECT source, count() AS t FROM \`$DB\`.usgs_mrdata_records GROUP BY source) AS b USING (source)
    WHERE a.l != b.t"
assert_query "the digest holds what the parser read" "
    SELECT (SELECT sum(rows) FROM \`$DB\`.usgs_mrdata_sources WHERE source = 'mrds_csv') = (SELECT count() FROM \`$DB\`.usgs_mrds)"

# The relational MRDS, against itself: every site has a Deposits row and a Coords row (the 2019
# dump: 304,632 and 305,009), and the 35 tables plus the dictionary are all there.
assert_query "relational MRDS has its 38 table files" "
    SELECT uniqExact(file) = 38 FROM \`$DB\`.usgs_mrdata_records WHERE source = 'mrds'"
assert_query "relational MRDS: one Deposits row per site" "
    SELECT count() = 304632 FROM \`$DB\`.usgs_mrdata_records WHERE source = 'mrds' AND file = 'Deposits'"
assert_query "the digest and the relational dump agree on almost every site" "
    SELECT count() > 300000 FROM \`$DB\`.usgs_mrds
    WHERE dep_id IN (SELECT toUInt32OrZero(record_id) FROM \`$DB\`.usgs_mrdata_records WHERE source = 'mrds' AND file = 'Deposits')"
assert_query "ARDF has its 7,425 sites, in NAD27" "
    SELECT count() = 7425 AND countIf(datum != 'D_North_American_1927') = 0
    FROM \`$DB\`.usgs_mrdata_records WHERE source = 'ardf'"
assert_query "USMIN polygons have outlines" "
    SELECT countIf(length(outline) > 0) / count() > 0.99 FROM \`$DB\`.usgs_mrdata_records
    WHERE source = 'usmin_topo' AND file LIKE '%-poly'"
assert_query "every position is on Earth" "
    SELECT countIf(abs(latitude) > 90 OR abs(longitude) > 180) = 0 FROM \`$DB\`.usgs_mrdata_records"

monitor_finish
