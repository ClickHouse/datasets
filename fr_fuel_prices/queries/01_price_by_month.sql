-- The French pump price of diesel and unleaded, month by month since 2007.
--
-- An average of the reports in each month, which slightly over-weights stations that report often;
-- for a strict price-at-a-moment use the latest report per station, as 03 does. The 2008 spike,
-- the 2020 trough and 2022 are all visible at a glance - and so is 2026, when diesel averaged
-- 2.34 euros in October, the highest month in the record.
SELECT
    toStartOfMonth(time) AS month,
    round(avgIf(toFloat64(price), fuel = 'Gazole'), 3) AS diesel,
    round(avgIf(toFloat64(price), fuel = 'SP95'), 3) AS sp95,
    bar(diesel, 0.8, 2.3, 50) AS diesel_bar
FROM fr_fuel_prices
WHERE price BETWEEN 0.3 AND 4
GROUP BY month
ORDER BY month;
