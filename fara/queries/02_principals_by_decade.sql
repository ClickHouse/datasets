-- Eighty years of foreign influence, by the decade a relationship was first registered: the
-- four countries that hired the most US agents in each decade. The 1950s are Cuba and the
-- Soviet Union, the 1980s Japan and Canada (trade), the 2020s Ukraine and the Gulf.
SELECT
    decade,
    groupArray(concat(country, ' (', toString(n), ')')) AS top_countries
FROM
(
    SELECT
        intDiv(toYear(foreign_principal_registration_date), 10) * 10 AS decade,
        country,
        count() AS n
    FROM datasets.fara_foreign_principals
    GROUP BY decade, country
    ORDER BY decade, n DESC
    LIMIT 4 BY decade
)
GROUP BY decade
ORDER BY decade
