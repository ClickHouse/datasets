#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows podcasts 4000000
# The feed URL is what the index is keyed on; two rows with the same one would mean the replace
# left part of an older snapshot behind.
assert_unique podcasts url
assert_unique podcasts id

# The ledger has to agree with the table. The load replaces rather than appends, so a mismatch
# here is not a double count - it is a swap that did not finish, or a ledger row written for a
# load that then failed.
assert_query "the newest snapshot's feed count matches the table" "
    SELECT (SELECT feeds FROM \`$DB\`.podcastindex_snapshots FINAL ORDER BY loaded_at DESC LIMIT 1)
         = (SELECT count() FROM \`$DB\`.podcasts)"
# The file is rebuilt daily and the update asks every morning. Three days of slack covers a
# weekend when Podcast Index does not rebuild it, and still catches an updater that has stopped.
assert_query "the snapshot is recent" "
    SELECT max(last_modified) >= now() - INTERVAL 3 DAY FROM \`$DB\`.podcastindex_snapshots FINAL"

# The categories array is built by dropping the empty slots of category1..category10, so an empty
# string in it means the filter stopped working.
assert_query "no empty strings among the categories" "
    SELECT countIf(has(categories, '')) = 0 FROM \`$DB\`.podcasts"
# Five is the most any feed uses of the ten the source offers; ten would mean the source changed.
assert_query "no feed carries more than ten categories" "
    SELECT max(length(categories)) <= 10 FROM \`$DB\`.podcasts"

# Timestamps. The clamp at zero is deliberate; a date in the future is not - it would mean the
# source handed us something DateTime cannot hold and the load pinned it instead of failing.
assert_query "no feed was updated in the future" "
    SELECT max(last_update) <= now() + INTERVAL 1 DAY FROM \`$DB\`.podcasts"
# Every feed is served from somewhere. 28 rows of 4.76 million had no host in the 2026-11
# snapshot - malformed URLs the index kept - so this is bounded rather than zero.
assert_query "feeds have a host" "
    SELECT countIf(host = '') / count() < 0.0001 FROM \`$DB\`.podcasts"

# Not an assertion, a measurement: what share of the index is still being updated. It is the one
# number that says whether this is a directory of live podcasts or an archive of dead ones.
log "feeds with an episode in the last year: $(ch_query "
    SELECT concat(toString(round(100 * countIf(newest_item_pubdate >= now() - INTERVAL 1 YEAR) / count(), 1)), '%')
    FROM \`$DB\`.podcasts")"
monitor_finish
