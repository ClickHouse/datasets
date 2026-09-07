#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows companies 15000000
assert_query "every company has a handle" "
    SELECT countIf(empty(handle)) = 0 FROM \`$DB\`.companies"
assert_query "nearly every company has a name" "
    SELECT countIf(empty(name)) / count() < 0.001 FROM \`$DB\`.companies"
assert_query "handles are unique" "
    SELECT count() = uniqExact(handle) FROM \`$DB\`.companies"
assert_query "country codes are two letters or absent" "
    SELECT countIf(country_code != '' AND NOT match(country_code, '^[A-Z]{2}\$')) = 0
    FROM \`$DB\`.companies"
assert_query "size bands are from the known set" "
    SELECT countIf(size NOT IN ('', '1-10', '11-50', '51-200', '201-500', '501-1K',
        '1K-5K', '5K-10K', '10K+')) = 0 FROM \`$DB\`.companies"
assert_query "most companies have a domain" "
    SELECT countIf(notEmpty(website)) / count() > 0.5 FROM \`$DB\`.companies"
monitor_finish
