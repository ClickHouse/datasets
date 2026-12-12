-- American coal: tons mined, hours worked and tons per miner-hour, every year since 2000.
-- From the operators' own employment and production reports. Production peaks in 2008 and halves
-- by 2020. Tons per hour fell for a decade as seams thinned and then recovered as the least
-- productive underground mines closed first. Only coal operators report production.
SELECT
    calendar_yr AS year,
    round(sum(annual_coal_prod) / 1e6, 1) AS million_tons,
    round(sum(annual_hrs) / 1e6, 1) AS million_hours,
    round(sum(annual_coal_prod) / sum(annual_hrs), 2) AS tons_per_hour,
    uniqExact(mine_id) AS mines_reporting
FROM datasets.msha_mines_prod_yearly
WHERE c_m_ind = 'C' AND calendar_yr < toYear(today())
GROUP BY year
ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'million_tons, million_hours';
