-- Which countries have the most active foreign-agent relationships in Washington right now:
-- every foreign principal still on a registrant's books (no termination date), by country, with
-- how many separate agents (law firms, PR shops, lobbyists) are working for that country.
SELECT
    country,
    count() AS active_principals,
    uniqExact(registration_number) AS agents,
    groupUniqArray(5)(foreign_principal) AS some_principals
FROM datasets.fara_foreign_principals
WHERE foreign_principal_termination_date IS NULL
GROUP BY country
ORDER BY active_principals DESC
LIMIT 1000
