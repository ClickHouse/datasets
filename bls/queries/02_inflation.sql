-- Inflation, the way it is reported: the twelve-month change in the CPI for all urban consumers.
--
-- `CUUR0000SA0` is the all-items index for the U.S. city average, not seasonally adjusted, which
-- is the series the headline number is computed from - the seasonally adjusted `CUSR0000SA0` is
-- for month-on-month changes, because a year-on-year change has the seasonality already divided
-- out of it.
--
-- `date IS NOT NULL` drops period M13, the annual average, which is stored in the same series as
-- a thirteenth month. Without it every year gets an extra point and the lag-12 comparison lines
-- December up against the year it belongs to.
SELECT
    date,
    round(value, 1) AS cpi,
    round((value / any(value) OVER (ORDER BY date ROWS BETWEEN 12 PRECEDING AND 12 PRECEDING) - 1) * 100, 1) AS yoy_pct
FROM bls_observations
WHERE series_id = 'CUUR0000SA0' AND date IS NOT NULL AND date >= '2019-01-01'
ORDER BY date
FORMAT Chart
SETTINGS chart_y = 'yoy_pct';
