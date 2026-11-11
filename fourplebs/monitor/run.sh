#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows fourplebs_posts 800000000
assert_min_rows fourplebs_boards 11

assert_query "the ledger counted what the table holds" "
    SELECT (SELECT sum(posts) FROM \`$DB\`.fourplebs_files FINAL
            WHERE dump = (SELECT argMax(dump, loaded_at) FROM \`$DB\`.fourplebs_files FINAL))
         = (SELECT count() FROM \`$DB\`.fourplebs_posts)"
assert_query "every board of the dump is loaded" "
    SELECT count() = 11 FROM \`$DB\`.fourplebs_files FINAL
    WHERE dump = (SELECT argMax(dump, loaded_at) FROM \`$DB\`.fourplebs_files FINAL)"
assert_query "the boards table agrees with the posts" "
    SELECT (SELECT sum(posts) FROM \`$DB\`.fourplebs_boards FINAL) = (SELECT count() FROM \`$DB\`.fourplebs_posts)"
assert_query "the eleven boards are the ones 4plebs archives" "
    SELECT count() = 11 FROM \`$DB\`.fourplebs_boards FINAL
    WHERE board IN ('pol','tv','tg','sp','x','adv','o','s4s','trv','hr','f')"
assert_query "/pol/ is about half of it" "
    SELECT posts / (SELECT sum(posts) FROM \`$DB\`.fourplebs_boards FINAL) BETWEEN 0.4 AND 0.6
    FROM \`$DB\`.fourplebs_boards FINAL WHERE board = 'pol'"

# The CSV dialect is MySQL's, not RFC 4180, and asagi2tsv is what bridges them. Every check
# below is really a check that the conversion did not shift a column.
assert_query "the archive starts in 2013 and runs to the dump" "
    SELECT min(time) < '2014-01-01' AND max(time) > now() - INTERVAL 400 DAY
    FROM \`$DB\`.fourplebs_posts"
assert_query "no post is dated before 4chan existed or after the dump" "
    SELECT countIf(time < '2003-10-01' OR time > now()) = 0 FROM \`$DB\`.fourplebs_posts"
assert_query "every post belongs to a thread" "
    SELECT countIf(thread_num = 0) = 0 FROM \`$DB\`.fourplebs_posts"
assert_query "an opening post is its own thread" "
    SELECT countIf(op AND num != thread_num) / countIf(op) < 0.001 FROM \`$DB\`.fourplebs_posts"
assert_query "capcodes are the letters Asagi uses" "
    SELECT countIf(length(capcode) > 1) = 0 FROM \`$DB\`.fourplebs_posts"
assert_query "country flags are two letters" "
    SELECT countIf(length(poster_country) NOT IN (0, 2)) = 0 FROM \`$DB\`.fourplebs_posts"
assert_query "media hashes are base-64 MD5" "
    SELECT countIf(length(media_hash) NOT IN (0, 24)) = 0 FROM \`$DB\`.fourplebs_posts"
assert_query "image dimensions are plausible" "
    SELECT countIf(media_w > 0 AND media_w < 20) / countIf(media_w > 0) < 0.01
    FROM \`$DB\`.fourplebs_posts"
assert_query "most posts have a comment" "
    SELECT countIf(comment != '') / count() > 0.8 FROM \`$DB\`.fourplebs_posts"
assert_query "almost everyone is Anonymous" "
    SELECT countIf(name = 'Anonymous') / count() > 0.95 FROM \`$DB\`.fourplebs_posts"

# The thing this archive has that 4chan does not.
assert_query "deleted posts were kept" "
    SELECT countIf(deleted) > 1000000 FROM \`$DB\`.fourplebs_posts"

# /pol/ overlaps fourchan_pol for 2016-06 to 2019-11, which is the only independent check
# there is on either dataset's post numbering and timestamps.
# `subnum = 0` matters: a ghost post - one made through FoolFuuka after the thread died on
# 4chan - reuses its parent's post number with an incrementing subnum, so joining on `num`
# alone matches a ghost against the original and finds four spurious disagreements in 19,165.
# (num, subnum) is the key. With that, every one of the 19,161 agrees to the second, which is
# what proves the America/New_York reinterpretation in extract/posts.sql.
assert_query "/pol/ agrees with fourchan_pol where they overlap" "
    SELECT countIf(abs(dateDiff('second', p.time, k.time)) > 1) = 0
    FROM (SELECT num, time FROM \`$DB\`.fourplebs_posts
          WHERE board = 'pol' AND subnum = 0
            AND time BETWEEN '2017-01-01' AND '2017-01-02' LIMIT 20000) AS p
    INNER JOIN \`$DB\`.fourchan_pol_posts AS k ON p.num = k.no"

monitor_finish
