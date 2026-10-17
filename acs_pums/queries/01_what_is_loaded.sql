-- What is in here: every vintage, how big its sample is, and what it weights up to.
--
-- The last column is the point of the whole dataset: a sample of three million people standing
-- in for a country of three hundred and thirty million.
SELECT vintage, period,
       formatReadableQuantity(count()) AS people_sampled,
       formatReadableQuantity(sum(PWGTP)) AS people_represented,
       round(sum(PWGTP) / count()) AS avg_weight,
       uniqExact(state) AS states
FROM acs_pums_person
GROUP BY vintage, period
ORDER BY period, vintage;
