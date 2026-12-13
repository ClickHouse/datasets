-- Lobbying on behalf of foreign-owned or foreign-controlled clients: the countries of the foreign
-- entities named on filings, by the number of distinct clients they stand behind.
SELECT
    country,
    uniqExact(client_id) AS clients,
    uniqExact(registrant_id) AS firms,
    groupUniqArray(5)(name) AS some_entities
FROM datasets.senate_lda_foreign_entities FINAL
WHERE filing_year >= 2023
GROUP BY country
ORDER BY clients DESC
LIMIT 1000
