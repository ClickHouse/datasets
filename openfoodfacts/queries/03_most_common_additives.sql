-- The food additives that turn up most often, by E-number.
--
-- `additives_tags` is what Open Food Facts recognised in the ingredient list, so the denominator
-- is products that have one. The names come from the taxonomy and are not in the table; the
-- usual suspects at the top are citric acid (E330), lecithins (E322), sodium carbonates (E500),
-- xanthan gum (E415) and ascorbic acid (E300).
WITH (SELECT countIf(ingredients_text != '') FROM openfoodfacts_products) AS with_ingredients
SELECT
    replaceOne(additive_tag, 'en:', '') AS additive,
    count() AS products,
    round(100 * count() / with_ingredients, 2) AS pct_of_products_with_ingredients
FROM openfoodfacts_products
ARRAY JOIN additives_tags AS additive_tag
GROUP BY additive
ORDER BY products DESC
LIMIT 1000;
