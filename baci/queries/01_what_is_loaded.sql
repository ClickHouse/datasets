-- The panel: how much trade, how many partners and products, year by year.
SELECT year,
       count() AS flows,
       uniqExact(exporter) AS exporters,
       uniqExact(product) AS products,
       round(sum(value) / 1e9, 2) AS trillion_usd      -- value is THOUSANDS of USD
FROM baci
GROUP BY year
ORDER BY year;
