#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# Hugging Face's own count at the pinned revision.
assert_min_rows datacomp 12799001169
assert_query "the table holds what the ledger says was loaded" "
    SELECT (SELECT count() FROM \`$DB\`.datacomp) = (SELECT sum(rows) FROM \`$DB\`.datacomp_files)"
assert_query "every one of the 23,874 files is in the ledger once, from one revision" "
    SELECT count() = 23874 AND uniqExact(path) = 23874 AND uniqExact(revision) = 1 FROM \`$DB\`.datacomp_files"
assert_query "every image has a host" "SELECT count() = 0 FROM \`$DB\`.datacomp WHERE domain = ''"
assert_query "the big image hosts are there" "
    SELECT count() > 10000000 FROM \`$DB\`.datacomp WHERE domain = 'i.pinimg.com'"
assert_query "CLIP scores are cosine similarities" "
    SELECT min(clip_l14_similarity_score) >= -1 AND max(clip_l14_similarity_score) <= 1
    FROM \`$DB\`.datacomp WHERE domain = 'i.pinimg.com'"

monitor_finish
