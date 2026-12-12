-- The share of each year's volumes that anyone in the United States can read in full.
--
-- The cliff is US copyright law. Works published before 1931 have entered the public domain (the
-- line moves forward one year every January), so nearly everything up to the 1920s is open; after
-- it, what is open is mostly US government documents, which have no copyright, and the books
-- HathiTrust's reviewers established were never renewed.
SELECT
    rights_date_used AS year,
    count() AS volumes,
    round(100 * countIf(access = 'allow') / count(), 1) AS open_pct,
    round(100 * countIf(access = 'allow' AND us_gov_doc_flag) / count(), 1) AS open_as_us_gov_doc_pct
FROM hathitrust_volumes
WHERE rights_date_used BETWEEN 1880 AND 1980
GROUP BY year
ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'open_pct, open_as_us_gov_doc_pct';
