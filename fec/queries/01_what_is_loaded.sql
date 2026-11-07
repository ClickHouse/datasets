-- Money in American federal politics, cycle by cycle.
--
-- `contributions` counts itemised gifts, not donors and not dollars. A committee only has to
-- name a contributor once their total for the cycle passes $200, so everything below that
-- threshold is in the summary totals and in none of these tables.
--
-- The two columns to read together are `contributions` and `median_gift`. Itemised gifts go
-- from 2.1 million in 2014 to 20.1 million in 2016 and 67.9 million in 2020, while the median
-- one falls from $500 to $27. That is the same event twice: online conduits made it worth
-- itemising a twenty-dollar donation, and the file stopped being a record of people who write
-- cheques.
SELECT cycle,
       count() AS contributions,
       uniqExact(cmte_id) AS committees_receiving,
       round(sum(amount) / 1e6) AS total_millions,
       round(avg(amount)) AS mean_gift,
       round(quantile(0.5)(amount)) AS median_gift
FROM fec_individual_contributions
WHERE amount > 0
GROUP BY cycle
ORDER BY cycle;
