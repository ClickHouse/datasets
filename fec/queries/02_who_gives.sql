-- The occupations that fund American politics.
--
-- `occupation` is free text typed by whoever filed the report, so it is a mess of spellings
-- and abbreviations and the same job appears a dozen ways. That is the honest state of the
-- data; normalising it is the work, and the upper-cased raw values are the starting point.
--
-- RETIRED is first by a wide margin in every modern cycle, and NOT EMPLOYED is high, which
-- is what you would expect of a dataset of people with $200 to spare.
SELECT upper(occupation) AS occupation,
       count() AS contributions,
       round(sum(amount) / 1e6, 1) AS total_millions,
       round(avg(amount)) AS mean_gift
FROM fec_individual_contributions
WHERE cycle >= 2020 AND amount > 0 AND occupation != ''
GROUP BY occupation
ORDER BY contributions DESC
LIMIT 1000;
