-- Who lobbied on the CHIPS and Science Act: every client whose report names it in the specific
-- issues, with the number of quarters and the agencies contacted. The specific-issues text is
-- free text, so a bill is found by its name or number.
SELECT
    f.client_name,
    count() AS activities,
    uniqExact(f.filing_year, f.filing_period) AS periods,
    groupUniqArrayArray(a.government_entities) AS contacted
FROM datasets.senate_lda_activities AS a FINAL
INNER JOIN datasets.senate_lda_filings AS f FINAL USING (filing_uuid)
WHERE a.filing_year BETWEEN 2021 AND 2023
  AND (a.description ILIKE '%CHIPS%' OR a.description ILIKE '%H.R. 4346%' OR a.description ILIKE '%H.R.4346%')
GROUP BY f.client_name
ORDER BY activities DESC
LIMIT 1000
