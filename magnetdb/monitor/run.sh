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

# Every file names a torrent and every torrent has files. A torrent's size is the sum of its files'
# sizes except in the source's own exceptions, measured at the load: 221,880 torrents miss files
# (the sum is smaller) and 61 have more than they declare. 128-bit sums: 4,038 files claim over
# 100 TB and a UInt64 sum wraps. Both tables are sorted by torrent id, so this streams.
assert_query "every file belongs to a torrent" "
    SELECT countIf(torrent_id NOT IN (SELECT id FROM $(t torrents))) = 0 FROM $(t files)"
assert_query "torrent sizes are the sums of their files but for 221,880 short and 61 over" "
    SELECT count() = 28606694 AND countIf(f.s < t.total_size) = 221880 AND countIf(f.s > t.total_size) = 61
    FROM $(t torrents) AS t
    INNER JOIN (SELECT torrent_id, sum(toUInt128(size)) AS s FROM $(t files) GROUP BY torrent_id) AS f
        ON f.torrent_id = t.id
    SETTINGS optimize_aggregation_in_order = 1, join_algorithm = 'full_sorting_merge',
             max_bytes_before_external_group_by = 2000000000"
# Columns that are empty in every row of this release; a new release that fills them needs the
# README updated.
assert_query "is_readme, content, container, garbage, group and website are empty" "
    SELECT countIf(is_readme) = 0 AND countIf(content IS NOT NULL) = 0 AND countIf(container IS NOT NULL) = 0
       AND countIf(garbage IS NOT NULL) = 0 AND countIf(\`group\` IS NOT NULL) = 0 AND countIf(website IS NOT NULL) = 0
    FROM $(t files)"
assert_query "8,583,857 files have encodingError" "SELECT countIf(encodingError) = 8583857 FROM $(t files)"

# The first and last discovery in the data; a time that did not convert would be at the epoch.
assert_query "discovery times run from 2019-01-01 21:19:20 to 2024-10-04 19:58:11" "
    SELECT min(discovered_on) = '2019-01-01 21:19:20' AND max(discovered_on) = '2024-10-04 19:58:11' FROM $(t torrents)"
# The IMDb matches the authors publish as matchedVideos_sample.csv: isVideo and matchScore > 138.
assert_query "1,562,572 video files match an IMDb title with a score over 138" "
    SELECT countIf(isVideo AND matchScore > 138) = 1562572 FROM $(t files)"

monitor_finish
