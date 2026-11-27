-- Which French supermarket chain is cheapest, compared on identical products. For every barcode
-- priced in at least three chains, each chain's median price is divided by the median across
-- chains, and each chain's figure is the median of those ratios.
--
-- Comparing the same barcode avoids the obvious trap of a chain looking cheap because people
-- photograph cheaper things there. Below 1.00 is cheaper than the typical chain.
WITH by_chain AS (
    SELECT product_code, location_osm_brand AS chain, median(price) AS p
    FROM open_prices
    WHERE location_osm_address_country_code = 'FR' AND currency = 'EUR'
      AND type = 'PRODUCT' AND location_osm_brand != '' AND duplicate_of IS NULL
      AND date >= today() - INTERVAL 2 YEAR
    GROUP BY product_code, chain
),
by_product AS (
    SELECT product_code, median(p) AS typical
    FROM by_chain GROUP BY product_code HAVING count() >= 3
)
SELECT
    chain,
    count() AS products_compared,
    round(median(p / typical), 3) AS price_index
FROM by_chain INNER JOIN by_product USING (product_code)
GROUP BY chain
HAVING products_compared >= 50
ORDER BY price_index;
