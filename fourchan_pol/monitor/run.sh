#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows fourchan_pol_posts 130000000
assert_min_rows fourchan_pol_threads 3200000
assert_min_rows fourchan_pol_entities 200000000

# The ledger is written per chunk, so it is an independent count of what the three passes
# produced. A pass that silently dropped rows shows up here and nowhere else.
assert_query "the ledger counted what the tables hold" "
    SELECT (SELECT sum(posts) FROM \`$DB\`.fourchan_pol_chunks FINAL) = (SELECT count() FROM \`$DB\`.fourchan_pol_posts)
       AND (SELECT sum(threads) FROM \`$DB\`.fourchan_pol_chunks FINAL) = (SELECT count() FROM \`$DB\`.fourchan_pol_threads)
       AND (SELECT sum(entities) FROM \`$DB\`.fourchan_pol_chunks FINAL) = (SELECT count() FROM \`$DB\`.fourchan_pol_entities)"
assert_query "the chunks are consecutive from 1" "
    SELECT max(chunk) = count() AND min(chunk) = 1 FROM \`$DB\`.fourchan_pol_chunks FINAL"

# Coverage: the corpus is June 2016 to November 2019 and nothing else.
assert_query "the corpus covers June 2016 to November 2019" "
    SELECT min(time) < '2016-07-01' AND max(time) > '2019-11-01' AND max(time) < '2020-01-01'
    FROM \`$DB\`.fourchan_pol_posts"
assert_query "every month of the period is present" "
    SELECT uniqExact(toStartOfMonth(time)) >= 41 FROM \`$DB\`.fourchan_pol_posts"
assert_query "a post belongs to a thread that exists" "
    SELECT countIf(t.thread = 0) = 0 FROM (
        SELECT thread FROM \`$DB\`.fourchan_pol_posts LIMIT 100000) AS p
    LEFT JOIN \`$DB\`.fourchan_pol_threads AS t ON p.thread = t.thread"
assert_query "the thread row counts match the posts" "
    SELECT (SELECT sum(posts) FROM \`$DB\`.fourchan_pol_threads) = (SELECT count() FROM \`$DB\`.fourchan_pol_posts)"
assert_query "about forty posts a thread" "
    SELECT avg(posts) BETWEEN 25 AND 60 FROM \`$DB\`.fourchan_pol_threads"

# Perspective scores. The trap is `perspectives: []` on a post with no comment; reading it as
# an object would score those zero and drag every average down.
assert_query "scores are present exactly where there is a comment" "
    SELECT countIf(com != '' AND toxicity IS NULL) / count() < 0.001
       AND countIf(com = '' AND toxicity IS NOT NULL) = 0
    FROM \`$DB\`.fourchan_pol_posts"
assert_query "all seven Perspective scores are in range" "
    SELECT countIf(toxicity NOT BETWEEN 0 AND 1) = 0 AND countIf(severe_toxicity NOT BETWEEN 0 AND 1) = 0
       AND countIf(inflammatory NOT BETWEEN 0 AND 1) = 0 AND countIf(profanity NOT BETWEEN 0 AND 1) = 0
       AND countIf(insult NOT BETWEEN 0 AND 1) = 0 AND countIf(obscene NOT BETWEEN 0 AND 1) = 0
       AND countIf(spam NOT BETWEEN 0 AND 1) = 0
    FROM \`$DB\`.fourchan_pol_posts"
assert_query "the scores are not all the same number" "
    SELECT uniqExact(round(toxicity, 3)) > 500 FROM \`$DB\`.fourchan_pol_posts"
assert_query "thread toxicity summaries agree with the posts" "
    SELECT abs(a - b) < 0.02 FROM (
        SELECT (SELECT avg(mean_toxicity) FROM \`$DB\`.fourchan_pol_threads WHERE thread % 997 = 0) AS a,
               (SELECT avg(toxicity) FROM \`$DB\`.fourchan_pol_posts WHERE thread % 997 = 0) AS b)"

# Entities. 17% of posts spell the key with three t's; losing them is a silent 17% loss.
assert_query "about two entities a post" "
    SELECT (SELECT count() FROM \`$DB\`.fourchan_pol_entities)
         / (SELECT count() FROM \`$DB\`.fourchan_pol_posts) BETWEEN 1.5 AND 2.5"
assert_query "the spaCy label set is the OntoNotes one" "
    SELECT uniqExact(label) BETWEEN 15 AND 20
       AND countIf(label = 'NORP') > 10000000 AND countIf(label = 'PERSON') > 10000000
    FROM \`$DB\`.fourchan_pol_entities"
assert_query "entity offsets are sane" "
    SELECT countIf(end <= start) / count() < 0.001 FROM \`$DB\`.fourchan_pol_entities"
assert_query "entity text is text" "
    SELECT countIf(text = '') / count() < 0.001 FROM \`$DB\`.fourchan_pol_entities"

# Post fields.
assert_query "almost everyone is Anonymous" "
    SELECT countIf(name = 'Anonymous') / count() > 0.95 FROM \`$DB\`.fourchan_pol_posts"
assert_query "country flags are two-letter codes" "
    SELECT countIf(length(country) NOT IN (0, 2)) = 0 FROM \`$DB\`.fourchan_pol_posts"
assert_query "the United States posts the most" "
    SELECT argMax(country, n) = 'US' FROM (
        SELECT country, count() AS n FROM \`$DB\`.fourchan_pol_posts WHERE country != '' GROUP BY country)"
assert_query "comments are the HTML 4chan serves" "
    SELECT countIf(position(com, '<br>') > 0) > 10000000 FROM \`$DB\`.fourchan_pol_posts"
assert_query "a quarter of posts have an attachment" "
    SELECT countIf(ext != '') / count() BETWEEN 0.1 AND 0.45 FROM \`$DB\`.fourchan_pol_posts"

monitor_finish
