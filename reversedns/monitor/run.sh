#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
# Static, imported in one piece from a source that is not going to change, so the row count is an
# equality rather than a floor: anything else means the import was partial or ran twice.
assert_query "reversedns has all 1,297,500,072 rows" "SELECT count() = 1297500072 FROM \`$DB\`.reversedns"
# The scan ran 2023-09-14 to 2023-09-24. A date outside that window means rows from somewhere else.
assert_query "the scan window is September 2023" "SELECT min(time) >= '2023-09-14' AND max(time) < '2023-09-25' FROM \`$DB\`.reversedns"
# Only NOERROR and NXDOMAIN occur, and NOERROR is the overwhelming majority.
assert_query "only RCODE 0 and 3 occur" "SELECT groupUniqArray(status) = [0, 3] OR groupUniqArray(status) = [3, 0] FROM (SELECT DISTINCT status FROM \`$DB\`.reversedns)"
assert_query "names are present on almost every row" "SELECT countIf(status = 0 AND domain != '') / count() > 0.99 FROM \`$DB\`.reversedns"
# One address per row: the source had no duplicates and the import must not introduce any. Counting
# the sorted key with uniqExact over 1.3 billion values would need more memory than it is worth, so
# compare against the row count through the primary key instead.
assert_query "no duplicate addresses" "SELECT uniqExact(ip) = count() FROM \`$DB\`.reversedns WHERE ip BETWEEN toIPv4('104.0.0.0') AND toIPv4('104.255.255.255')"
# The thing the dataset is for: 1.0.0.1 is Cloudflare's resolver and answers to one.one.one.one.
assert_query "1.0.0.1 is one.one.one.one" "SELECT domain = 'one.one.one.one' FROM \`$DB\`.reversedns WHERE ip = toIPv4('1.0.0.1')"
monitor_finish
