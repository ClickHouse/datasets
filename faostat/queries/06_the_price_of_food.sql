-- Is food rising faster than everything else? Food against general consumer prices, by country.
--
-- `CP` carries the general consumer price index and the food index on the same 2015 = 100 basis
-- for about 190 countries, which makes the comparison legitimate - national statistics offices
-- publish the two separately and on incompatible bases.
--
-- Note where the information lives: in this domain the *item* is the index and the *element* is
-- just "Value". That is the opposite of the production domains, where the item is a crop and the
-- element is what is measured about it. Look before assuming.
SELECT
    area,
    round(anyIf(value, item LIKE 'Consumer Prices, Food Indices%'), 1) AS food_index,
    round(anyIf(value, item LIKE 'Consumer Prices, General Indices%'), 1) AS general_index,
    round(anyIf(value, item LIKE 'Consumer Prices, Food Indices%')
        - anyIf(value, item LIKE 'Consumer Prices, General Indices%'), 1) AS food_premium
FROM faostat_observations
WHERE dataset = 'CP' AND element = 'Value' AND year = 2023
  AND item NOT LIKE '%weighted average%'
  AND toUInt32OrZero(area_code) < 5000 AND area_code != '351'
GROUP BY area
HAVING food_index > 0 AND general_index > 0
ORDER BY food_premium DESC
LIMIT 25;
