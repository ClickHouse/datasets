-- The most prolific inventors, by disambiguated inventor_id - one person across all their patents,
-- whatever spelling each patent used - with the place they most often gave when they filed.
SELECT i.inventor_id,
       any(i.disambig_inventor_name_first) AS first_name,
       any(i.disambig_inventor_name_last) AS last_name,
       count() AS patents,
       min(p.patent_date) AS first_grant,
       max(p.patent_date) AS last_grant,
       topKIf(1)(concat(l.disambig_city, ', ', l.disambig_country), l.location_id != '')[1] AS usual_location
FROM uspto_patents_g_inventor_disambiguated AS i
INNER JOIN uspto_patents_g_patent AS p USING (patent_id)
LEFT JOIN uspto_patents_g_location_disambiguated AS l ON l.location_id = i.location_id
GROUP BY i.inventor_id
ORDER BY patents DESC
LIMIT 1000;
