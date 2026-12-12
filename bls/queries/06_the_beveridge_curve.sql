-- The Beveridge curve: job openings against unemployment, the shape labour economists argue about.
--
-- Each point is a month. The curve normally slopes down - when unemployment is high there are few
-- vacancies - and it shifted outward after 2020 in a way that had not happened since the 1970s:
-- the same unemployment rate came with far more unfilled jobs. This is the two series that
-- argument is conducted in, both from this dataset, joined on the month.
--
-- JTS000000000000000JOR is the JOLTS job openings rate, seasonally adjusted, total nonfarm.
-- LNS14000000 is the household survey's unemployment rate, which is the one everybody quotes.
SELECT
    toStartOfYear(o.date) AS year,
    round(avg(o.value), 1) AS job_openings_rate,
    round(avg(u.value), 1) AS unemployment_rate
FROM bls_observations AS o
INNER JOIN bls_observations AS u ON u.date = o.date AND u.series_id = 'LNS14000000'
WHERE o.series_id = 'JTS000000000000000JOR' AND o.date IS NOT NULL
GROUP BY year
ORDER BY year
FORMAT Chart;
