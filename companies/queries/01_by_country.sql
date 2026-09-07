-- Where the seventeen million are registered. The skew towards the United States is the dataset's,
-- not the world's: it is built from LinkedIn, and so it sees the countries LinkedIn sees.
SELECT
    country_code,
    count() AS companies,
    round(100 * count() / (SELECT count() FROM datasets.companies), 2) AS pct,
    countIf(size IN ('1001-5000', '5001-10000', '10001+')) AS large
FROM datasets.companies
WHERE notEmpty(country_code)
GROUP BY country_code
ORDER BY companies DESC
LIMIT 30;
