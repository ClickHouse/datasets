-- One company through the record: SpaceX's federal contracts by fiscal year and agency. A recipient
-- is matched by its parent UEI, which survives renames and subsidiaries, once it is known; the
-- name is used here to find it.
WITH (SELECT any(recipient_parent_uei) FROM datasets.usaspending_contracts
      WHERE recipient_parent_name = 'SPACE EXPLORATION TECHNOLOGIES CORP' AND recipient_parent_uei != '') AS uei
SELECT
    action_date_fiscal_year AS fiscal_year,
    awarding_agency_name,
    round(sum(federal_action_obligation) / 1e6, 1) AS million_usd,
    count() AS transactions
FROM datasets.usaspending_contracts
WHERE recipient_parent_uei = uei
GROUP BY fiscal_year, awarding_agency_name
ORDER BY fiscal_year, million_usd DESC
