-- Why summing across every area double-counts the planet, and the one aggregate that hides
-- among the countries.
--
-- 'World', 'Africa', 'European Union (27)' and 'Net Food Importing Developing Countries' sit in
-- the same column as Belgium. Summing `value` over every area counts most of the world several
-- times - once as itself, once for its continent, once for every overlapping grouping, once for
-- the world. FAO's aggregate area codes are 5000 and above, so excluding them is the first fix.
--
-- It is not enough. **Area code 351, "China", is an aggregate too**, of 41 "China, mainland",
-- 96 Hong Kong, 128 Macao and 214 Taiwan - and its code is below 5000, among the countries. For
-- wheat in 2022 it is 137.7 million tonnes counted twice, which is exactly the gap between
-- "every country" and FAO's own World figure.
--
-- The same number four ways. The last two agree.
SELECT
    round(sum(value) / 1e6) AS everything_mt,
    round(sumIf(value, toUInt32OrZero(area_code) < 5000) / 1e6) AS codes_under_5000_mt,
    round(sumIf(value, toUInt32OrZero(area_code) < 5000 AND area_code != '351') / 1e6) AS real_countries_mt,
    round(anyIf(value, area = 'World') / 1e6) AS faos_world_mt
FROM faostat_observations
WHERE dataset = 'QCL' AND item = 'Wheat' AND element = 'Production' AND year = 2022;
