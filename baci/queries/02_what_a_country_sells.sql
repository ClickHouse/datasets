-- One country's export basket, and how concentrated it is. The top of this list is the
-- single-commodity exporters; the diversified manufacturers are nowhere near it.
SELECT c.country_name,
       round(sum(b.v) / 1e6, 1) AS exports_billion_usd,
       uniqExact(b.product) AS products,
       -- Share of exports in the single largest product.
       round(max(b.product_share) * 100, 1) AS top_product_pct,
       argMax(p.description, b.product_share) AS top_product
FROM
(
    SELECT exporter, product, sum(value) AS v,
           v / sum(v) OVER (PARTITION BY exporter) AS product_share
    FROM baci WHERE year = 2023
    GROUP BY exporter, product
) AS b
INNER JOIN baci_countries AS c ON c.country_code = b.exporter
INNER JOIN baci_products AS p ON p.product = b.product AND p.hs = 'HS92'
GROUP BY c.country_name
HAVING exports_billion_usd > 20
ORDER BY top_product_pct DESC
LIMIT 20;
