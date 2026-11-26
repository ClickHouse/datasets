-- How much of what each country's shelves carry is ultra-processed.
--
-- NOVA group 4 is "ultra-processed food and drink products" in the NOVA classification, which
-- Open Food Facts computes from the ingredient list - so only products with ingredients entered
-- get a group, and that is what `classified` counts. A product sold in several countries counts in
-- each of them.
--
-- Read this as a statement about the database as much as about the countries: it is what
-- contributors in each country have scanned, and people scan packaged food, not vegetables.
SELECT
    replaceOne(country_tag, 'en:', '') AS country,
    count() AS classified,
    round(100 * countIf(nova_group = 4) / count(), 1) AS pct_ultra_processed,
    round(100 * countIf(nova_group = 1) / count(), 1) AS pct_unprocessed
FROM openfoodfacts_products
ARRAY JOIN countries_tags AS country_tag
WHERE nova_group IS NOT NULL
  AND country_tag != 'en:world'   -- "sold everywhere", not a country
GROUP BY country
HAVING classified >= 20000
ORDER BY pct_ultra_processed DESC;
