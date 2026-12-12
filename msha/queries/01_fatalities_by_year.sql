-- Mining deaths in the United States, year by year since 2000, coal against metal/non-metal.
-- Degree of injury 01 is a fatality on MSHA Form 7000-1. Coal's deaths fell from the
-- thirties and forties (48 in 2010, the year of Upper Big Branch) to about ten as coal itself
-- shrank; read it next to the hours worked in msha_mines_prod_yearly before calling it safety.
SELECT
    cal_yr AS year,
    countIf(degree_injury_cd = '01' AND coal_metal_ind = 'C') AS coal_deaths,
    countIf(degree_injury_cd = '01' AND coal_metal_ind = 'M') AS metal_nonmetal_deaths,
    countIf(degree_injury_cd IN ('02', '03', '04', '05')) AS lost_time_or_disabling,
    count() AS reports
FROM datasets.msha_accidents
GROUP BY year
ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'coal_deaths, metal_nonmetal_deaths';
