-- Which industries are made of small firms and which of large ones.
SELECT
    industry,
    count() AS companies,
    round(countIf(size = '1-10') / count(), 3) AS micro,
    round(countIf(size IN ('10K+', '5K-10K')) / count(), 4) AS very_large
FROM companies
WHERE notEmpty(industry) AND notEmpty(size)
GROUP BY industry
ORDER BY companies DESC
LIMIT 1000;
