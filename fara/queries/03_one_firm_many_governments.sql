-- The registrants that have represented the most different countries over their lifetime - the
-- big Washington law and PR firms whose foreign book spans half the world.
SELECT
    registration_number,
    any(registrant_name) AS registrant,
    uniqExact(country) AS countries,
    count() AS principals,
    min(foreign_principal_registration_date) AS first,
    max(coalesce(foreign_principal_termination_date, today())) AS last
FROM datasets.fara_foreign_principals
GROUP BY registration_number
ORDER BY countries DESC
LIMIT 1000
