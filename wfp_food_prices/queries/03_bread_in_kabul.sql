-- The price of bread in Kabul, in afghani and in dollars, through the 2021 change of government.
-- Between January 2021 and January 2022 it went from 50 to 43 afghani, and from 65 to 42 cents.
--
-- WFP files Kabul as an aggregate - an average over the city's markets - which is why
-- `price_flag` is not filtered here. The dollar column is the local price at WFP's exchange
-- rate for the month.
SELECT
    date,
    price AS afn_per_kg,
    usd_price AS usd_per_kg
FROM wfp_food_prices
WHERE country_iso3 = 'AFG' AND market = 'Kabul' AND commodity = 'Bread'
  AND price_type = 'Retail' AND date >= '2019-01-01'
ORDER BY date
FORMAT Chart
SETTINGS chart_y = 'usd_per_kg';
