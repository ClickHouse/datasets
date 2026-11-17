#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows tinystories 4900000
assert_min_rows tinystories_v2 2500000

# The corpus is static - a published artifact of a paper, not a feed - so these are exact where
# they can be. A changed count means the upstream files changed, which is worth knowing.
# A rate, not a zero: 210 of the 4,967,871 records arrive with a summary, a prompt and its three
# words but no story text. Scattered across shards and complete in every other field, so this is
# the corpus and not the load. 0.004%, and the threshold is set to catch a real regression.
assert_query "almost every story has text" "
    SELECT countIf(empty(story)) / count() < 0.001 FROM \`$DB\`.tinystories"
assert_query "every V2 story has text" "
    SELECT countIf(empty(story)) = 0 FROM \`$DB\`.tinystories_v2"
assert_query "ids are dense and unique" "
    SELECT max(id) + 1 = count() AND uniqExact(id) = count() FROM \`$DB\`.tinystories"
assert_query "V2 ids are dense and unique within a split" "
    SELECT countIf(n != c OR u != c) = 0 FROM (
        SELECT max(id) + 1 AS n, count() AS c, uniqExact(id) AS u
        FROM \`$DB\`.tinystories_v2 GROUP BY split)"
assert_query "both splits of V2 are present" "
    SELECT arraySort(groupUniqArray(split)) = ['train', 'validation'] FROM \`$DB\`.tinystories_v2"

# The instructions are the reason this variant was chosen over the plain text, so check they
# arrived. Not every story has features - an empty features list is normal and common - but the
# words are three per story by construction, and a story with none means the metadata was lost.
assert_query "the required words survived the load" "
    SELECT countIf(empty(words)) / count() < 0.01 FROM \`$DB\`.tinystories"
assert_query "the prompt survived the load" "
    SELECT countIf(empty(prompt)) / count() < 0.01 FROM \`$DB\`.tinystories"
# Substring and not hasToken: the instruction gives a stem and the story inflects it, so a story
# told to use "rescue" says "rescued". And a rate, not a zero - the model was asked, not forced.
assert_query "stories use the words they were given" "
    SELECT avg(arrayExists(w -> position(lowerUTF8(story), lowerUTF8(w)) > 0, words)) > 0.9
    FROM (SELECT words, story FROM \`$DB\`.tinystories WHERE notEmpty(words) LIMIT 2000)"
assert_query "only the two models wrote these" "
    SELECT hasAll(['GPT-4', 'GPT-3.5'], arraySort(groupUniqArray(source))) FROM \`$DB\`.tinystories"

monitor_finish
