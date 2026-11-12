#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_query "metrica_hits has exactly 8873898 rows" "SELECT count() = 8873898 FROM \`$DB\`.metrica_hits"
# visits_v1 is a CollapsingMergeTree, so count() is not a property of the data - it depends on
# how far the merges have got, and OPTIMIZE FINAL at the end of the load removes another 1,648
# rows on top. The documented 1,680,609 is the row count of the source file, which is what you
# see in ClickHouse's own tutorial because it does not merge afterwards; this table has merged,
# holds 1,678,366, and both numbers are right.
#
# sum(Sign) is the figure that does not move: collapsing cancels a +1 against a -1 and leaves
# the sum alone, so this is the same assertion made in a way that survives a merge.
assert_query "metrica_visits holds 1,675,070 logical visits" \
    "SELECT sum(Sign) = 1675070 FROM \`$DB\`.metrica_visits"
assert_query "metrica_visits is the collapsing table it claims to be" \
    "SELECT countIf(Sign = -1) > 0 AND count() < 1680609 FROM \`$DB\`.metrica_visits"
assert_query "metrica_hits_100m has 100 M rows" "SELECT count() = 100000000 FROM \`$DB\`.metrica_hits_100m"
monitor_finish
