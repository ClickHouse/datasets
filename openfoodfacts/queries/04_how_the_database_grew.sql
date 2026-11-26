-- How the database grew, year by year, and who added the products.
--
-- Two kinds of growth. Bulk imports - the USDA Branded Food Products database in 2017
-- (`usda-ndb-import`) and again through the producer platform in 2020 (`org-database-usda`),
-- other manufacturers' uploads (`org-...`) - arrive in one go. Everything else is a scan: a
-- person pointing a phone at a barcode the database does not know yet. Since 2018 most of those
-- scans come not through Open Food Facts' own app but through apps built on its API, which
-- create a product when one is missing - `kiliweb` is Yuka, and `macrofactor`, `foodvisor` and
-- the calorie counters behind it are the same story. That is why the volunteer era of 2012-16
-- is a few thousand products a year and the app era is half a million.
--
-- `created` is when the product entered Open Food Facts, not when it went on sale.
SELECT
    toYear(created) AS year,
    count() AS products_added,
    countIf(creator LIKE '%import%' OR startsWith(creator, 'org-')) AS by_imports_and_producers,
    count() - by_imports_and_producers AS by_scans,
    topK(3)(creator) AS biggest_creators
FROM openfoodfacts_products
WHERE created > 0
GROUP BY year
ORDER BY year;
