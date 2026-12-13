-- The sugariest breakfast cereals, by brand.
--
-- `categories_tags` includes every parent category, so `en:breakfast-cereals` catches mueslis,
-- flakes and puffed cereals alike. A brand needs at least 30 cereals with a stated sugar content
-- to qualify, which keeps out one-product brands and typos. Sugars are grams per 100 g, and NULL
-- - not stated - is excluded by avg() on its own; a stated 0 is counted.
--
-- The upper bound throws out values that cannot be right for a dry product (more sugar than
-- product): crowd-sourced entry occasionally puts per-serving or kJ figures in the wrong box.
--
-- `brands_tags` is not as normalised as the other tag arrays: a brand not yet in the taxonomy
-- is `xx:<as typed>`, so one brand appears as 'kellogg-s', 'xx:kellogg-s' and 'xx:Kellogg's'.
-- The first line of the SELECT folds those together; without it Kellogg's splits in three.
SELECT
    replaceRegexpAll(lower(replaceRegexpOne(brand_tag, '^xx:', '')), '[^a-z0-9]+', '-') AS brand,
    count() AS cereals,
    round(avg(sugars_100g), 1) AS avg_sugars_100g,
    round(quantileExact(0.5)(sugars_100g), 1) AS median_sugars_100g,
    countIf(nutriscore_grade IN ('a', 'b')) AS nutriscore_a_or_b
FROM openfoodfacts_products
ARRAY JOIN arrayDistinct(arrayMap(b -> replaceRegexpAll(lower(replaceRegexpOne(b, '^xx:', '')), '[^a-z0-9]+', '-'),
                                  brands_tags)) AS brand_tag
WHERE has(categories_tags, 'en:breakfast-cereals')
  AND sugars_100g BETWEEN 0 AND 100
GROUP BY brand
HAVING cereals >= 30
ORDER BY avg_sugars_100g DESC
LIMIT 1000;
