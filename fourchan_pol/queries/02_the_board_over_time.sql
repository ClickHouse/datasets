-- /pol/ month by month: how much was posted, by how many flags, and how toxic it was.
--
-- The volume tells the story of the period. The corpus opens in the summer of 2016 with the
-- US presidential campaign, peaks around the election that November, and then grows again
-- through 2017 and 2018 as the board got larger rather than busier - the posts-per-thread
-- figure barely moves while the thread count climbs.
--
-- The mean toxicity is the flatter and more interesting line: it sits around 0.4 for the whole
-- three and a half years. Whatever changed on /pol/ over this period, the average post did not
-- get measurably nastier; there were simply more of them.
SELECT toStartOfMonth(time) AS month,
       count() AS posts,
       uniqExact(thread) AS threads,
       countIf(ext != '') AS with_image,
       uniqExact(country) AS flags,
       round(avg(toxicity), 4) AS mean_toxicity,
       round(100 * countIf(toxicity > 0.8) / countIf(toxicity IS NOT NULL), 1) AS pct_over_0_8
FROM fourchan_pol_posts
WHERE time >= '2016-07-01' AND time < '2019-12-01'
GROUP BY month
ORDER BY month
FORMAT Chart
SETTINGS chart_y = 'posts';
