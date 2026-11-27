-- The lean season in Malawi's maize markets. Maize is harvested in April and May and runs short
-- before the next harvest, and the price follows the stock.
--
-- Each market-year's prices are divided by that year's average, so the column is the typical
-- price in each calendar month relative to the year - a seasonal shape that holds across very
-- different inflation rates.
SELECT
    toMonth(date) AS month,
    round(median(price / year_avg), 2) AS vs_year_average,
    bar(median(price / year_avg), 0.6, 1.4, 40) AS chart
FROM wfp_food_prices
INNER JOIN (
    SELECT market_id, toYear(date) AS year, avg(price) AS year_avg
    FROM wfp_food_prices
    WHERE country_iso3 = 'MWI' AND commodity = 'Maize' AND price_type = 'Retail' AND price_flag = 'actual'
    GROUP BY market_id, year
    HAVING count() = 12
) AS y ON y.market_id = wfp_food_prices.market_id AND y.year = toYear(wfp_food_prices.date)
WHERE country_iso3 = 'MWI' AND commodity = 'Maize' AND price_type = 'Retail' AND price_flag = 'actual'
GROUP BY month
ORDER BY month;
