-- The 2022 fuel rebate, week by week. On 1 April 2022 the French state started paying 18 cents a litre off every litre sold, raised it to 30 cents on 1 September, cut it to 10 cents on 16 November and ended it on 31 December.
--
-- The rebate was applied at the pump, so it is in these prices: watch diesel fall in the first week
-- of April and again in the first week of September, and climb back when the rebate shrank.
SELECT
    toStartOfWeek(time, 1) AS week,
    round(avgIf(toFloat64(price), fuel = 'Gazole'), 3) AS diesel,
    round(avgIf(toFloat64(price), fuel = 'E10'), 3) AS e10,
    bar(diesel, 1.5, 2.2, 50) AS diesel_bar
FROM fr_fuel_prices
WHERE time >= '2022-01-01' AND time < '2023-03-01' AND price BETWEEN 0.3 AND 4
GROUP BY week
ORDER BY week;
