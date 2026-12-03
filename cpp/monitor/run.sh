#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# The Cloud source's count on 2026-12-02; the copy is checked against it exactly at the end.
assert_min_rows cpp 1676976211
assert_query "the ClickHouse repository is there" "
    SELECT count() > 1000 FROM \`$DB\`.cpp WHERE org = 'ClickHouse' AND repo = 'ClickHouse'"
assert_query "size is the length of the content" "
    SELECT countIf(size != length(content)) = 0 FROM \`$DB\`.cpp WHERE org = 'ClickHouse'"
assert_query "sha1 is the SHA1 of the content" "
    SELECT countIf(sha1 != SHA1(content)) = 0 FROM \`$DB\`.cpp WHERE org = 'ClickHouse'"
assert_query "the text index finds a known identifier" "
    SELECT count() > 0 FROM \`$DB\`.cpp WHERE org = 'ClickHouse' AND hasToken(content, 'MergeTreeData')"

monitor_finish
