-- How much more a brand drug costs than its generic, in the newest list. For a brand product
-- NADAC also publishes the price of the corresponding generic, so the premium is one division.
--
-- The median brand costs many times its generic; the tail is drugs whose brand price kept rising
-- after generics arrived.
WITH (SELECT max(as_of_date) FROM nadac) AS latest
SELECT
    count() AS brand_products,
    round(quantileExact(0.5)(toFloat64(nadac_per_unit / corresponding_generic_nadac_per_unit)), 1) AS median_premium,
    round(quantileExact(0.9)(toFloat64(nadac_per_unit / corresponding_generic_nadac_per_unit)), 1) AS p90_premium,
    argMax(ndc_description, nadac_per_unit / corresponding_generic_nadac_per_unit) AS biggest,
    round(max(toFloat64(nadac_per_unit / corresponding_generic_nadac_per_unit))) AS biggest_premium
FROM nadac
WHERE as_of_date = latest
  AND classification_for_rate_setting != 'G'
  AND corresponding_generic_nadac_per_unit > 0;
