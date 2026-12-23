-- What a share of IBM actually cost, week by week, unadjusted for the four splits it went through.
-- This is the point of the dataset: a split-adjusted history would show IBM opening the 1970s in the
-- tens of dollars, because every split since then has been applied backwards to the old prices. It
-- did not. It cost about $365.
SELECT
    toMonday(date) AS week,
    round(avg(price), 2) AS avg_price,
    max(high) AS peak
FROM stocks_daily
WHERE symbol = 'IBM'
GROUP BY week
ORDER BY week
FORMAT Chart
SETTINGS chart_y = 'avg_price';
