#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# 569,267 series (308,738 active) and 6,436 tags on 2026-11-28.
assert_min_rows mangabaka_series 540000
assert_min_rows mangabaka_tags 6000
assert_query "at least 290,000 active series" "
    SELECT countIf(state = 'active') >= 290000 FROM \`$DB\`.mangabaka_series"

# The catalogue is edited all day, so the newest edit in a dump is from the hours before it.
assert_query "the newest edit is at most three days old" "
    SELECT max(last_updated_at) >= now() - INTERVAL 3 DAY FROM \`$DB\`.mangabaka_series"

assert_query "merged rows, and only merged rows, point at the series they were merged into" "
    SELECT countIf(state = 'merged' AND merged_with IS NULL) = 0
       AND countIf(state != 'merged' AND merged_with IS NOT NULL) = 0
    FROM \`$DB\`.mangabaka_series"
# 17 of 260,526 merge targets were not in the dump on 2026-11-28 (deleted since, presumably).
assert_query "almost every merge target is a series that is loaded" "
    SELECT countIf(merged_with NOT IN (SELECT id FROM \`$DB\`.mangabaka_series)) < 100
    FROM \`$DB\`.mangabaka_series WHERE state = 'merged'"
assert_query "every relation points at a series that is loaded" "
    SELECT countIf(r.to_series_id NOT IN (SELECT id FROM \`$DB\`.mangabaka_series)) = 0
    FROM \`$DB\`.mangabaka_series ARRAY JOIN relationships_v2 AS r"
assert_query "every tag on a series is in the vocabulary" "
    SELECT countIf(t.id NOT IN (SELECT id FROM \`$DB\`.mangabaka_tags)) = 0
    FROM \`$DB\`.mangabaka_series ARRAY JOIN tags_v2 AS t"

# convert.py rejects unknown keys, but not a known one that stops being filled.
assert_query "the nested columns are populated" "
    SELECT sum(length(titles)) > 1500000 AND sum(length(tags_v2)) > 3500000
       AND sum(length(sources)) > 900000 AND sum(length(publishers)) > 250000
       AND countIf(cover_url IS NOT NULL) > 500000
    FROM \`$DB\`.mangabaka_series"
assert_query "all seven upstream sites appear in sources" "
    SELECT length(groupUniqArray(s.site)) = 7 FROM \`$DB\`.mangabaka_series ARRAY JOIN sources AS s"
assert_query "ratings are on MangaBaka's 0-100 scale" "
    SELECT min(rating) >= 0 AND max(rating) <= 100 FROM \`$DB\`.mangabaka_series"
assert_query "types and content ratings are the documented ones" "
    SELECT countIf(type NOT IN ('manga', 'manhwa', 'manhua', 'novel', 'oel', 'other')) = 0
       AND countIf(content_rating NOT IN ('safe', 'suggestive', 'erotica', 'pornographic')) = 0
    FROM \`$DB\`.mangabaka_series"
assert_unique mangabaka_series id

monitor_finish
