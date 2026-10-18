-- Why this dataset exists: uk_price_paid has postcodes and no coordinates.
--
-- `concat(postcode1, ' ', postcode2)` rebuilds the form ONSPD publishes - every postcode here
-- has exactly one space, which the monitor asserts, so the join is exact. No `terminated`
-- filter: a sale from 1998 happened at a postcode that may since have been retired, and
-- excluding those would silently drop the older half of the transactions.
--
-- Requires uk_price_paid to be loaded.
SELECT c.local_authority_code,
       count() AS sales,
       round(avg(p.price)) AS avg_price,
       round(avg(c.latitude), 3) AS lat,
       round(avg(c.longitude), 3) AS lon
FROM uk_price_paid AS p
INNER JOIN uk_postcodes AS c ON c.postcode = concat(p.postcode1, ' ', p.postcode2)
WHERE p.date >= '2023-01-01' AND c.latitude IS NOT NULL
GROUP BY c.local_authority_code
HAVING sales > 500
ORDER BY avg_price DESC
LIMIT 25;
