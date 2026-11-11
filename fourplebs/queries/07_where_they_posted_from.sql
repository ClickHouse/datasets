-- The country flags, on the boards that show them.
--
-- 4chan displays a flag on /pol/ and /sp/, derived from the poster's IP; the IP itself is not
-- in this dump and never was. Everywhere else `poster_country` is empty, which is why this
-- query has to say which boards it is talking about.
--
-- The United States is about half of /pol/. The shape below it is not a population ranking -
-- it is a ranking of who was awake, posting in English, and not behind a VPN, and the last of
-- those is why a few small countries appear far above their size.
SELECT poster_country AS country,
       countIf(board = 'pol') AS pol,
       countIf(board = 'sp') AS sp,
       count() AS posts,
       round(100 * count() / (SELECT countIf(poster_country != '') FROM fourplebs_posts), 2) AS pct,
       toDate(min(time)) AS first
FROM fourplebs_posts
WHERE poster_country != ''
GROUP BY country
ORDER BY posts DESC
LIMIT 30;
