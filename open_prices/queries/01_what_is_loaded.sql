-- Where the prices come from, by country and by kind of proof. France dominates, because the
-- project and most of its contributors started there.
--
-- A PRICE_TAG proof is a photo of a shelf label and usually yields one price; a RECEIPT yields
-- one per line. GDPR_REQUEST and SHOP_IMPORT are bulk imports - a contributor's purchase history
-- obtained from a retailer, or a shop's own price list - so a few proofs carry thousands of prices.
SELECT
    location_osm_address_country_code AS country,
    count() AS prices,
    uniqExact(location_id) AS shops,
    uniqExact(owner) AS contributors,
    countIf(proof_type = 'PRICE_TAG') AS from_tags,
    countIf(proof_type = 'RECEIPT') AS from_receipts,
    countIf(proof_type IN ('GDPR_REQUEST', 'SHOP_IMPORT')) AS imported,
    min(date) AS first_seen
FROM open_prices
GROUP BY country
ORDER BY prices DESC
LIMIT 1000;
