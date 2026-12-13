-- The revolving door: lobbyists active in 2025 who declared a former job as a member of Congress,
-- chief of staff, or staff of a congressional committee, and how many clients they lobbied for.
SELECT
    lobbyist_id,
    any(first_name) AS first_name,
    any(last_name) AS last_name,
    uniqExact(client_id) AS clients,
    any(covered_position) AS declared
FROM datasets.senate_lda_activity_lobbyists FINAL
WHERE filing_year = 2025
  AND (covered_position ILIKE '%chief of staff%' OR covered_position ILIKE '%member of congress%'
       OR covered_position ILIKE '%committee%' OR covered_position ILIKE '%U.S. Senator%')
GROUP BY lobbyist_id
ORDER BY clients DESC
LIMIT 1000
