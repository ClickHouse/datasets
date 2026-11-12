-- The images. Every file 4plebs archived, as bytes, joined to the post that carried it.
--
-- 4chan deletes images within hours and 4plebs does not, so this is the picture half of an
-- imageboard archive that nothing else holds in a queryable form: about 32 terabytes across
-- eleven boards, published by 4plebs' operator on the Internet Archive as per-board tarballs
-- and loaded here as rows.
--
--     -- The image on a post, by post number.
--     SELECT i.image FROM datasets.fourplebs_images AS i
--     INNER JOIN datasets.fourplebs_posts AS p
--         ON p.board = i.board AND p.media_orig = i.media_orig
--     WHERE p.board = 'pol' AND p.num = 456789012
--
-- `media_orig` is 4chan's own name for the file - a millisecond timestamp and a counter - and
-- it is the join key. It is unique within a board and is what the tarballs are named by, so no
-- mapping table is needed. `media_filename` on the post is what the *poster* called it, which
-- is not unique and is frequently a lie.
--
-- **One image, many posts.** The same file reposted is one row here and many rows in
-- fourplebs_posts: /pol/ alone has 132.0 million posts carrying a file and 132.0 million
-- distinct file names, but across the archive the same picture is posted again and again, and
-- `media_hash` on the post - a base-64 MD5 - is what identifies it across boards.
--
-- `image` is stored with `CODEC(NONE)` on purpose. JPEG, PNG and WebM are already compressed;
-- running LZ4 over them costs processor time on every read and write and returns a fraction of
-- a percent. The column is the file, byte for byte, as 4chan served it.
--
-- What the images are is what [`fourplebs`](./) is: uncurated 4chan, including the parts of it
-- that are illegal to look for and everything described in that README. Nothing here has been
-- filtered, scored or classified.
ATTACH TABLE datasets.fourplebs_images UUID 'f962d97e-64eb-54da-9295-631b7da6767f'
(
    board LowCardinality(String),
    media_orig String,                          -- '1714000003295836.jpg'; joins fourplebs_posts
    bytes UInt32,                               -- the file's length, as the tarball recorded it
    image String CODEC(NONE)
)
ENGINE = MergeTree
ORDER BY (board, media_orig)
-- Two settings that are about the size of this table rather than about its meaning.
--
-- A tarball becomes one part, and the parts are between one and forty-seven gigabytes. Left
-- alone, ClickHouse would merge them up to its 150 GB default - rewriting thirty-two terabytes
-- through object storage several times over for no gain, because a part this size is already
-- read efficiently. Fifty gigabytes is the ceiling, which costs one pass at most.
--
-- And `parts_to_throw_insert` has to clear the 3,921 tarballs: the default of 3,000 would stop
-- the load four-fifths of the way through with "Too many parts".
SETTINGS disk = 'datasets', refresh_parts_interval = 21600,
         max_bytes_to_merge_at_max_space_in_pool = 53687091200,
         parts_to_delay_insert = 8000, parts_to_throw_insert = 12000;
