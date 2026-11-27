-- What a kilogram of rice costs at retail, in dollars, country by country, over the last year.
-- Each country's figure is the median over its markets and months, from prices collected in
-- markets rather than WFP's averages.
--
-- Rice comes in many WFP commodities - imported, local, high and low quality - and all are taken
-- together here; `kinds` counts how many. Yemen's top place is an artefact: its dollar prices are
-- converted at about 238 rial to the dollar, the old official rate, several times stronger than
-- what the rial buys in the markets these prices come from.
SELECT
    country_iso3,
    round(median(usd_price), 2) AS usd_per_kg,
    uniqExact(commodity) AS kinds,
    uniqExact(market_id) AS markets,
    bar(median(usd_price), 0, 2.5, 30) AS chart
FROM wfp_food_prices
WHERE commodity LIKE 'Rice%' AND unit = 'KG' AND price_type = 'Retail' AND price_flag = 'actual'
  AND date >= today() - INTERVAL 12 MONTH AND usd_price IS NOT NULL
GROUP BY country_iso3
HAVING markets >= 5
ORDER BY usd_per_kg DESC;
