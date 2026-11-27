-- Price per kilogram against Nutri-Score, for French groceries. Open Prices carries the product's
-- grade from Open Food Facts, and its package size turns a jar price into a price per kilogram.
--
-- Only products sold by weight in grams are used, so the division means the same thing for every
-- row. Whether healthier food costs more is the question; the medians are the answer this data
-- gives for the shops its contributors use.
SELECT
    upper(product_nutriscore_grade) AS nutriscore,
    count() AS prices,
    uniqExact(product_code) AS products,
    round(median(toFloat64(price) / product_product_quantity * 1000), 2) AS eur_per_kg
FROM open_prices
WHERE location_osm_address_country_code = 'FR' AND currency = 'EUR' AND type = 'PRODUCT'
  AND product_nutriscore_grade IN ('a', 'b', 'c', 'd', 'e')
  AND product_product_quantity_unit = 'g' AND product_product_quantity >= 50
  AND duplicate_of IS NULL
GROUP BY nutriscore
ORDER BY nutriscore;
