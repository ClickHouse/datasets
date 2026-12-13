-- Informational materials are what agents must file when they distribute anything on a foreign
-- principal's behalf: press releases, op-eds, social media campaigns, letters to Congress.
-- Which countries' agents have filed the most since 2017, when the filings went online at volume.
SELECT
    foreign_principal_country AS country,
    count() AS filings,
    uniqExact(registration_number) AS agents,
    max(date_stamped) AS latest
FROM datasets.fara_registrant_docs
WHERE document_type = 'Informational Materials' AND date_stamped >= '2017-01-01'
GROUP BY country
ORDER BY filings DESC
LIMIT 1000
