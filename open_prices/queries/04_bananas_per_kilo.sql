-- The price of a kilogram of bananas, country by country. Loose produce has no barcode, so it is
-- priced by category - `en:bananas` - per kilogram.
--
-- Only countries with a dozen or more observations are shown, in their own currency, with the
-- organic share alongside: `en:organic` in `labels_tags` is what separates the two prices you
-- see side by side in a shop.
SELECT
    location_osm_address_country_code AS country,
    currency,
    count() AS prices,
    round(median(price), 2) AS median_per_kg,
    round(medianIf(price, has(labels_tags, 'en:organic')), 2) AS organic_per_kg,
    round(countIf(has(labels_tags, 'en:organic')) / count(), 2) AS organic_share
FROM open_prices
WHERE category_tag = 'en:bananas' AND price_per = 'KILOGRAM' AND duplicate_of IS NULL
GROUP BY country, currency
HAVING prices >= 12
ORDER BY prices DESC;
