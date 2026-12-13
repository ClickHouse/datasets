-- What a 400 g jar of Nutella cost, shop by shop, as contributors saw it. The same barcode is
-- priced in five countries and dozens of shops.
--
-- The table is sorted by barcode, so one product's prices read a single granule. Prices are in
-- the shop's currency; filter on `currency` before comparing.
SELECT
    date,
    location_osm_address_country_code AS country,
    location_osm_brand AS chain,
    location_osm_address_city AS city,
    price,
    currency,
    price_is_discounted AS discounted
FROM open_prices
WHERE product_code = '3017620422003' AND duplicate_of IS NULL
ORDER BY date DESC
LIMIT 1000;
