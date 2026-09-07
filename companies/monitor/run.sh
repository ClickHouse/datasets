#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows companies 15000000
assert_query "every company has a handle and a name" "
    SELECT countIf(empty(handle) OR empty(name)) = 0 FROM \`$DB\`.companies"
assert_query "handles are unique" "
    SELECT count() = uniqExact(handle) FROM \`$DB\`.companies"
assert_query "country codes are two letters or absent" "
    SELECT countIf(country_code != '' AND NOT match(country_code, '^[A-Z]{2}\$')) = 0
    FROM \`$DB\`.companies"
assert_query "size bands are from the known set" "
    SELECT countIf(size NOT IN ('', '1-10', '11-50', '51-200', '201-500', '501-1000',
        '1001-5000', '5001-10000', '10001+')) = 0 FROM \`$DB\`.companies"
assert_query "most companies have a domain" "
    SELECT countIf(notEmpty(website)) / count() > 0.5 FROM \`$DB\`.companies"
monitor_finish
