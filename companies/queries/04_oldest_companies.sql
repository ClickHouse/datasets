-- The oldest entries. Some are genuinely medieval - breweries, mines, universities - and some are a
-- typo in a form, which is a good illustration of what self-reported metadata is worth.
SELECT founded, name, website, industry, city, country_code
FROM datasets.companies
WHERE founded BETWEEN 1000 AND 1800
ORDER BY founded
LIMIT 40;
