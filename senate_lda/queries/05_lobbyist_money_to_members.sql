-- Whom lobbyists' political money honours: contributions reported on LD-203 forms in 2024 under
-- federal election law, by honoree as written by the filer. A contribution appears once per
-- report, so amended reports can repeat one; the report's filing_type tells them apart.
SELECT
    honoree_name,
    count() AS contributions,
    sum(amount) AS usd,
    uniqExact(registrant_id) AS registrants
FROM datasets.senate_lda_contribution_items FINAL
WHERE filing_year = 2024 AND contribution_type = 'feca' AND honoree_name != ''
GROUP BY honoree_name
ORDER BY usd DESC
LIMIT 1000
