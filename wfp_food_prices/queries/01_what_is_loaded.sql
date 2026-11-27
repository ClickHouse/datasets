-- How WFP's coverage grew, year by year. A handful of series in the early 1990s became half a
-- million prices a year by 2021.
--
-- The jump in 2020 is real coverage, not a change of method: WFP expanded remote market
-- monitoring during the pandemic. `aggregate_share` is the part that is WFP's own averages
-- rather than prices collected in one market.
SELECT
    toYear(date) AS year,
    count() AS prices,
    uniqExact(country_iso3) AS countries,
    uniqExact(market_id) AS markets,
    uniqExact(commodity_id) AS commodities,
    round(countIf(price_flag != 'actual') / count(), 2) AS aggregate_share
FROM wfp_food_prices
GROUP BY year
ORDER BY year;
