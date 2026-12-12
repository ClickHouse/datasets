-- /pol/ over thirteen years, with toxicity for the window where it is known.
--
-- This dataset has /pol/ from 2013 and no scores; [`fourchan_pol`](../fourchan_pol/) has scores
-- and only 2016-06 to 2019-11. They are the same board and the same post numbers, so the join
-- is on `num` and the result is the long series with the enriched window inside it.
--
-- What it shows is that the volume moved enormously over the period and the measured toxicity
-- barely moved at all. Whatever happened to /pol/ between 2013 and 2019, the average post did
-- not get nastier; there were just far more of them.
SELECT toStartOfQuarter(p.time) AS quarter,
       count() AS posts,
       countIf(p.deleted) AS deleted,
       countIf(k.no > 0) AS scored,
       round(avg(k.toxicity), 4) AS mean_toxicity
FROM fourplebs_posts AS p
LEFT JOIN fourchan_pol_posts AS k ON p.num = k.no
WHERE p.board = 'pol' AND p.num % 50 = 0
GROUP BY quarter
ORDER BY quarter
FORMAT Chart
SETTINGS chart_y = 'posts';
