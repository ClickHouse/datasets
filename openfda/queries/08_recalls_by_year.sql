-- Recalled products by year and kind. Class I is the most serious: use may cause serious harm or death.
SELECT
    toYear(recall_initiation_date) AS year,
    product_type,
    count() AS products,
    countIf(classification = 'Class I') AS class_1,
    uniqExact(recalling_firm) AS firms
FROM openfda_enforcement
WHERE recall_initiation_date >= '2012-01-01'
GROUP BY year, product_type
ORDER BY year, product_type;
