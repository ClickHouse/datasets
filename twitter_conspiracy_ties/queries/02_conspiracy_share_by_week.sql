-- The share of contacts with a conspiracy narrative, by week.
--
-- It is about 0.2% and jumps above 1% in one week, that of 23 May 2022: the World Economic Forum met
-- in Davos and monkeypox was in the news. The dates are inferred from the week numbers, see the README.
SELECT
    week_start,
    round(100 * sum(conspiracy_count) / sum(conspiracy_count + other_count), 3) AS percent_conspiracy
FROM twitter_conspiracy_ties
GROUP BY week_start
ORDER BY week_start
FORMAT Chart;
