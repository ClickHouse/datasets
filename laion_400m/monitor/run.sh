#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# The cleaned release's own count (laion/relaion400m at the pinned revision); populate checked the
# table against it row for row when the load finished.
assert_min_rows laion_400m 361020613
assert_query "exactly the cleaned release's rows" "SELECT count() = 361020613 FROM \`$DB\`.laion_400m"
assert_query "all 410 original files in the ledger, once each" "
    SELECT count() = 410 AND uniqExact(file) = 410 AND min(file) = 0 AND max(file) = 409 FROM \`$DB\`.laion_400m_files"
assert_query "the table holds what the ledger says was kept" "
    SELECT (SELECT count() FROM \`$DB\`.laion_400m) = (SELECT sum(kept) FROM \`$DB\`.laion_400m_files)"
assert_query "every row has both embeddings, 512 dimensions each" "
    SELECT countIf(length(image_embedding) != 512 OR length(text_embedding) != 512) = 0 FROM \`$DB\`.laion_400m"
assert_unique laion_400m id
monitor_finish
