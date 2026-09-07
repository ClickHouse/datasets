-- The densest cities, and what each is for.
SELECT
    city,
    any(country_code) AS country,
    count() AS companies,
    topK(3)(industry) AS top_industries
FROM datasets.companies
WHERE notEmpty(city)
GROUP BY city
ORDER BY companies DESC
LIMIT 30;
