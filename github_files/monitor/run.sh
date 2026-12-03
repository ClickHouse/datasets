#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# The Cloud source's count on 2026-12-02; the copy is checked against it exactly at the end.
assert_min_rows github_files 10912921624
# path is the sort key, so a prefix reads one range.
assert_query "a known repository is there" "
    SELECT count() > 10 FROM \`$DB\`.github_files WHERE startsWith(path, '/0--------------------------------------@Trivia-Crack-DNS.zip::')"
assert_query "size, sha1 and is_valid_utf8 describe the content" "
    SELECT countIf(size != length(content) OR sha1 != SHA1(content) OR is_valid_utf8 != isValidUTF8(content)) = 0
    FROM \`$DB\`.github_files WHERE startsWith(path, '/0--------------------------------------@')"

monitor_finish
