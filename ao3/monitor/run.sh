#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# A frozen release, so the counts are exact, not minimums.
assert_query "ao3_works holds exactly the 7,269,693 works of the release" "
    SELECT count() = 7269693 AND uniqExact(work_number) = 7269693 AND max(work_number) = 7269693
    FROM \`$DB\`.ao3_works"
assert_query "ao3_tags holds exactly the 14,467,138 tags of the release" "
    SELECT count() = 14467138 AND uniqExact(id) = 14467138 FROM \`$DB\`.ao3_tags"
assert_query "works run from AO3's opening in 2008 to the day of the release" "
    SELECT min(creation_date) = '2008-09-13' AND max(creation_date) = '2021-02-26' FROM \`$DB\`.ao3_works"

# The release is not quite self-consistent, and these are its numbers: 8,213 of 119,146,249 tag
# references on works name a tag the tags file does not have, and 20 mergers point nowhere. More
# than that would mean the load, not the release, lost rows.
assert_query "all but 8,213 tag references on works resolve" "
    SELECT countIf(t NOT IN (SELECT id FROM \`$DB\`.ao3_tags)) = 8213 AND count() = 119146249
    FROM \`$DB\`.ao3_works ARRAY JOIN tags AS t"
assert_query "all but 20 mergers point at a tag that is loaded" "
    SELECT countIf(merger_id NOT IN (SELECT id FROM \`$DB\`.ao3_tags)) = 20
    FROM \`$DB\`.ao3_tags WHERE merger_id IS NOT NULL"
assert_query "names were redacted for 12,845,163 tags, as released" "
    SELECT countIf(name = 'Redacted') = 12845163 FROM \`$DB\`.ao3_tags"
assert_query "the five ratings are tags 9 to 13" "
    SELECT groupArray(name) = ['Not Rated', 'General Audiences', 'Teen And Up Audiences', 'Mature', 'Explicit']
    FROM (SELECT name FROM \`$DB\`.ao3_tags WHERE id BETWEEN 9 AND 13 ORDER BY id)"
assert_query "the booleans are not all one value" "
    SELECT countIf(complete) BETWEEN 1 AND count() - 1 AND countIf(restricted) BETWEEN 1 AND count() - 1
    FROM \`$DB\`.ao3_works"

monitor_finish
