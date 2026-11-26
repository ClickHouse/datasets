-- Look a product up by its barcode, the way the Open Food Facts app does after a scan.
--
-- The table is sorted by `code`, so this reads one granule. 3017620422003 is a 400 g jar of
-- Nutella. The last two columns show how to
-- reach a field that is not a column: everything else is in `doc`, here the product name in
-- French and the first three ingredients of the parsed ingredient tree, with their estimated
-- share of the recipe.
SELECT
    code,
    product_name,
    brands,
    quantity,
    nutriscore_grade,
    nova_group,
    energy_kcal_100g,
    sugars_100g,
    fat_100g,
    additives_tags,
    JSONExtractString(doc, 'product_name_fr') AS product_name_fr,
    arrayMap(i -> (JSONExtractString(i, 'text'), round(JSONExtractFloat(i, 'percent_estimate'), 1)),
             arraySlice(JSONExtractArrayRaw(doc, 'ingredients'), 1, 3)) AS top_ingredients
FROM openfoodfacts_products
WHERE code = '3017620422003'
FORMAT Vertical;
