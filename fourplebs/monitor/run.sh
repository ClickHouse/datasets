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

# The images, which load separately and over weeks, so these are written to pass while the load
# is still running: they check shape rather than completeness.
if [ "$(ch_query "SELECT count() FROM \`$DB\`.fourplebs_image_files FINAL")" != 0 ]; then
    assert_query "every image names a board the archive has" "
        SELECT count() = 0 FROM \`$DB\`.fourplebs_images
        WHERE board NOT IN ('pol','tv','tg','sp','x','adv','o','s4s','trv','hr','f')"
    assert_query "no image is empty" "
        SELECT countIf(bytes = 0) = 0 FROM \`$DB\`.fourplebs_images"

    # The only two checks here that have to look inside the blob, and therefore the only two
    # that are sampled. `image` is 6.02 TiB and a String column cannot be read a prefix at a
    # time - asking for substring(image, 1, 2) reads all of it. Run whole, the magic-number
    # check below was still going after eight and a half hours and 1.63 TiB, starving every
    # loader on the machine; over this sample it answers in 50 seconds and 15 GiB.
    #
    # Per board rather than a modulo, because the sample has to be *contiguous* to be cheap:
    # rows are ordered by (board, media_orig), so taking the first N of each board reads a few
    # whole granules, while one-row-in-a-thousand touches every granule and saves nothing.
    # Granules here are about fifteen rows, not 8192, because index_granularity_bytes caps them
    # at 10 MB and the average image is 706 KB.
    #
    # What both guard against is systemic and would show in any sample: a streaming reader that
    # paired a tar member with the wrong contents, or wrote a truncated blob. Both are
    # per-file failures, and every board is represented here.
    sample="SELECT media_orig, bytes, image FROM \`$DB\`.fourplebs_images
            WHERE (board, media_orig) IN (
                SELECT board, media_orig FROM \`$DB\`.fourplebs_images
                LIMIT ${FOURPLEBS_SAMPLE_PER_BOARD:-2000} BY board)"
    assert_query "the stored length is the length the tarball recorded" "
        SELECT countIf(length(image) != bytes) = 0 FROM ($sample)"
    # The extension is in the name and the magic number is in the bytes. A rate, not a zero:
    # 4chan did accept the odd file whose extension is a lie, and measured on the first hundred
    # thousand images exactly two were (a JPEG called .png and a PNG called .gif), 0.002%.
    assert_query "the file extension matches the bytes" "
        SELECT (countIf(endsWith(media_orig, '.jpg') AND hex(substring(image, 1, 2)) != 'FFD8')
              + countIf(endsWith(media_orig, '.png') AND hex(substring(image, 1, 4)) != '89504E47')
              + countIf(endsWith(media_orig, '.gif') AND substring(image, 1, 3) != 'GIF'))
             / count() < 0.001
        FROM ($sample)"
    assert_query "the images join to the posts" "
        SELECT count() > 0 FROM (
            SELECT i.media_orig FROM \`$DB\`.fourplebs_images AS i
            INNER JOIN \`$DB\`.fourplebs_posts AS p
                ON p.board = i.board AND p.media_orig = i.media_orig
            LIMIT 100)"
    # The table may lead the ledger and must never lag it. The ledger row for a tarball is
    # written after its images are inserted, so while a load is running the table is ahead by
    # whatever is in flight - caught here on 2026-11-16 as `tv` holding exactly 20,000 more
    # than the ledger counted, which is one max_insert_block_size, with no duplicate
    # media_orig anywhere. Asserting equality makes this check fail for the whole of a load
    # that takes weeks. The other direction is a real failure: rows the ledger claims and the
    # table does not have are rows that were lost. One tarball is at most ~70,000 images.
    assert_query "the table holds everything the ledger counted, per board" "
        SELECT countIf(i.n < f.n OR i.n - f.n > 100000) = 0 FROM
            (SELECT board, sum(images) AS n FROM \`$DB\`.fourplebs_image_files FINAL GROUP BY board) AS f
        INNER JOIN
            (SELECT board, count() AS n FROM \`$DB\`.fourplebs_images GROUP BY board) AS i
        USING (board)"
fi

monitor_finish
