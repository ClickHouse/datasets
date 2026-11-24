#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
# No freshness check: the crawl at the source has stopped for months at a time (2025-10-14 to
# 2025-11-30, 2026-05-13 to 2026-11-19), and a gap there is not a fault here.
assert_query "the history since 2024-06-08 is loaded (614 M distinct pages up to 2026-11-21)" "SELECT count() > 600000000 AND min(date) = '2024-06-08' FROM \`$DB\`.minicrawl"
assert_query "no page is in the table twice for the newest day" "SELECT count() = uniqExact(domain) FROM \`$DB\`.minicrawl WHERE date = (SELECT max(date) FROM \`$DB\`.minicrawl)"
assert_query "rank parsed: no zero ranks" "SELECT countIf(rank = 0) = 0 FROM \`$DB\`.minicrawl WHERE date = (SELECT max(date) FROM \`$DB\`.minicrawl)"
assert_query "success rate above 60% on the newest day" "SELECT avg(success) > 0.6 FROM \`$DB\`.minicrawl WHERE date = (SELECT max(date) FROM \`$DB\`.minicrawl)"
assert_query "both text indexes exist" "SELECT count() = 2 FROM system.data_skipping_indices WHERE database = '$DB' AND table = 'minicrawl' AND type = 'text'"
monitor_finish
