#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# The 2024 release, fetched by info hash (every piece hash-checked), so the counts are exact and
# are the ones the authors document.
t() { echo "\`$DB\`.magnetdb_$1"; }
assert_query "torrents: the documented 28,606,694 rows" "SELECT count() = 28606694 FROM $(t torrents)"
assert_query "files: the documented 950,660,089 rows" "SELECT count() = 950660089 FROM $(t files)"
assert_unique magnetdb_torrents id
assert_unique magnetdb_files id

# A torrent's files are its files: every file names a torrent, and every torrent's size is the
# sum of its files' sizes.
assert_query "every file belongs to a torrent" "
    SELECT countIf(torrent_id NOT IN (SELECT id FROM $(t torrents))) = 0 FROM $(t files)"
assert_query "torrent sizes are the sums of their files" "
    SELECT countIf(t.total_size != f.s) = 0
    FROM $(t torrents) AS t
    INNER JOIN (SELECT torrent_id, sum(size) AS s FROM $(t files) GROUP BY torrent_id) AS f ON f.torrent_id = t.id
    SETTINGS max_bytes_before_external_group_by = 3000000000, join_algorithm = 'grace_hash'"

# The crawl ran from December 2018 to October 2024; a time that did not convert would be at the epoch.
assert_query "discovery times are inside the crawl" "
    SELECT min(discovered_on) >= '2018-12-01' AND max(discovered_on) < '2024-10-06' FROM $(t torrents)"
# The IMDb matches the authors publish as matchedVideos_sample.csv: isVideo and matchScore > 138.
assert_query "1,562,572 video files match an IMDb title with a score over 138" "
    SELECT countIf(isVideo AND matchScore > 138) = 1562572 FROM $(t files)"

monitor_finish
