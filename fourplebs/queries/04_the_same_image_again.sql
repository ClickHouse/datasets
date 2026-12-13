-- The images posted most often, by MD5.
--
-- The files themselves are not in this dataset - 4plebs publishes those separately and they run
-- to twenty terabytes - but the hash is, so the reposting is measurable. The top of this list is
-- a board's visual vocabulary: the handful of reaction images that get posted hundreds of
-- thousands of times over a decade.
--
-- `boards` above one means the same bytes travelled: an image that appears on /pol/ and /tv/
-- and /sp/ is a 4chan-wide meme rather than a board one. `filenames` is how many different names
-- the same bytes arrived under, which separates re-saving from sharing.
SELECT media_hash,
       count() AS posts,
       uniqExact(board) AS boards,
       uniqExact(media_filename) AS filenames,
       any(media_w) AS width,
       any(media_h) AS height,
       formatReadableSize(any(media_size)) AS size,
       toDate(min(time)) AS first,
       toDate(max(time)) AS last
FROM fourplebs_posts
WHERE media_hash != ''
GROUP BY media_hash
ORDER BY posts DESC
LIMIT 1000;
