-- Drugs still on the market whose last listed patent expires next.
SELECT
    products.brand_name[1] AS brand,
    products.active_ingredients[1].name AS ingredients,
    products.application_full_name[1] AS company,
    max(arrayMax(arrayMap(x -> assumeNotNull(x.expiration_date), patents))) AS last_patent_expires
FROM openfda_drug_orange_book
WHERE notEmpty(patents) AND products.marketing_status[1] != 'DISCONTINUED'
GROUP BY ALL
HAVING last_patent_expires >= today()
ORDER BY last_patent_expires, brand
LIMIT 1000;
