#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows pwned_passwords 1800000000
assert_query "all sixteen prefix chunks are present" "
    SELECT uniqExact(substring(hash, 1, 1)) = 16 FROM \`$DB\`.pwned_passwords"
assert_query "hashes are uppercase hex" "
    SELECT count() = 0 FROM \`$DB\`.pwned_passwords WHERE NOT match(hash, '^[0-9A-F]{40}$') LIMIT 1000000"
assert_query "'password' is in there, a lot" "
    SELECT count > 1000000 FROM \`$DB\`.pwned_passwords WHERE hash = upper(hex(SHA1('password')))"
assert_query "no zero counts" "SELECT count() = 0 FROM \`$DB\`.pwned_passwords WHERE count = 0"
monitor_finish
