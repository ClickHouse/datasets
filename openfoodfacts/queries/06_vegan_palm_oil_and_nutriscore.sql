-- Does "vegan" mean healthier? The Nutri-Score of products by their vegan status.
--
-- `ingredients_analysis_tags` is Open Food Facts' reading of the ingredient list: each product
-- is en:vegan, en:non-vegan, en:maybe-vegan or en:vegan-status-unknown, and likewise for
-- vegetarian and palm oil. It is computed, not claimed - a label saying "vegan" is in
-- `labels_tags` instead, and the two disagree more often than you would think.
--
-- Nutri-Score grades a (best) to e; the shares below are of products that have a grade.
SELECT
    replaceOne(arrayFirst(t -> t LIKE '%vegan%', ingredients_analysis_tags), 'en:', '') AS vegan_status,
    count() AS graded,
    round(100 * countIf(nutriscore_grade = 'a') / count(), 1) AS pct_a,
    round(100 * countIf(nutriscore_grade = 'b') / count(), 1) AS pct_b,
    round(100 * countIf(nutriscore_grade = 'c') / count(), 1) AS pct_c,
    round(100 * countIf(nutriscore_grade = 'd') / count(), 1) AS pct_d,
    round(100 * countIf(nutriscore_grade = 'e') / count(), 1) AS pct_e,
    round(100 * countIf(has(ingredients_analysis_tags, 'en:palm-oil')) / count(), 1) AS pct_with_palm_oil
FROM openfoodfacts_products
WHERE nutriscore_grade IN ('a', 'b', 'c', 'd', 'e')
  AND vegan_status != ''
GROUP BY vegan_status
ORDER BY graded DESC;
