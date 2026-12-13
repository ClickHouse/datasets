-- The images posted most often, by MD5.
--
-- 4chan deleted the files years ago and this dataset never had them, but it kept the hash, so
-- the reposting is still measurable. The top of this list is the board's visual vocabulary -
-- the handful of image macros that were posted tens of thousands of times over three years -
-- and `filenames` shows how many different names the same bytes arrived under, which is a
-- decent proxy for whether it was being shared or re-saved.
--
-- `first` and `last` bracket the life of a meme. A hash with a span of a week was a news cycle;
-- one with a span of three years was furniture.
SELECT md5,
       count() AS posts,
       uniqExact(filename) AS filenames,
       uniqExact(thread) AS threads,
       any(ext) AS ext,
       formatReadableSize(any(fsize)) AS size,
       toDate(min(time)) AS first,
       toDate(max(time)) AS last
FROM fourchan_pol_posts
WHERE md5 != ''
GROUP BY md5
ORDER BY posts DESC
LIMIT 1000;
