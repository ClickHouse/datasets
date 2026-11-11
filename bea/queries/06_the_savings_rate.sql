-- The personal saving rate, monthly since 1959, by decade.
--
-- One of the few NIPA series published monthly, and one of the few macro numbers whose shape
-- everybody recognises: a steady decline from 12% in the 1970s to under 3% before 2008, a jump
-- in the recession, and the spike to 32% in April 2020 when the government sent cheques and
-- there was nothing open to spend them in.
SELECT
    intDiv(toYear(date), 10) * 10 AS decade,
    round(avg(value), 1) AS mean_saving_rate_pct,
    round(min(value), 1) AS low,
    round(max(value), 1) AS high,
    argMax(period, value) AS highest_month
FROM bea_observations
WHERE series = 'A072RC' AND freq = 'M'
GROUP BY decade
ORDER BY decade;
