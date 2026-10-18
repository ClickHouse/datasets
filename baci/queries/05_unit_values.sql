-- Price per ton, which is what having both value and quantity buys you - and the reason
-- quantity is nullable. A flow with no reported tonnage has no unit value, and averaging it in
-- as zero would make every product look cheaper than it is.
SELECT p.description,
       count() AS flows,
       countIf(b.quantity IS NULL) AS flows_without_tonnage,
       round(sum(b.value) / nullIf(sum(b.quantity), 0), 2) AS usd_per_kg   -- thousand USD / ton
FROM baci AS b
INNER JOIN baci_products AS p ON p.product = b.product AND p.hs = b.hs
WHERE b.year = 2023 AND substring(b.product, 1, 2) = '09'   -- coffee, tea, spices
GROUP BY p.description
HAVING flows > 100
ORDER BY usd_per_kg DESC
LIMIT 15;
