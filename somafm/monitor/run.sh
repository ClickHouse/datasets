#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# A frozen snapshot: the loader is pinned to the source's last commit, so these are exact.
assert_query "somafm_plays holds the snapshot's 101,299 plays" "
    SELECT count() = 101299 FROM \`$DB\`.somafm_plays"
assert_query "somafm_channels holds the snapshot's 37 channels" "
    SELECT count() = 37 FROM \`$DB\`.somafm_channels"
assert_query "(channel, played_at) is unique" "
    SELECT uniqExact(channel, played_at) = count() FROM \`$DB\`.somafm_plays"
assert_query "every play's channel is in somafm_channels" "
    SELECT count() = 0 FROM \`$DB\`.somafm_plays
    WHERE channel NOT IN (SELECT id FROM \`$DB\`.somafm_channels)"
# A parse that fell back to a default would put plays at 1970 or now; the window is fixed.
assert_query "every play is inside the collector's window" "
    SELECT min(played_at) >= toDateTime('2023-08-25 00:00:00', 'America/Los_Angeles')
       AND max(played_at) <  toDateTime('2023-09-04 00:00:00', 'America/Los_Angeles')
    FROM \`$DB\`.somafm_plays"
assert_query "artist and title are filled in on every play" "
    SELECT countIf(artist = '' OR title = '') = 0 FROM \`$DB\`.somafm_plays"

monitor_finish
