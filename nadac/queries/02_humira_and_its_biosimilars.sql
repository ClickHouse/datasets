-- What a Humira pen cost a pharmacy, month by month. It nearly tripled in nine years, from
-- $1,148 in 2013 to $3,364 in 2023, and then stopped.
--
-- 2023 is when biosimilars reached the US market. The original's invoice price stopped rising
-- but did not fall - the competition happened in rebates, which NADAC does not see.
-- 00074433902 is the 40 mg/0.8 ml pen, priced per pen; the table is sorted by NDC, so one drug's
-- whole history reads a few granules.
SELECT
    toStartOfMonth(as_of_date) AS month,
    round(avg(nadac_per_unit), 2) AS usd_per_pen,
    bar(avg(nadac_per_unit), 0, 3500, 40) AS chart
FROM nadac
WHERE ndc = '00074433902'
GROUP BY month
ORDER BY month;
