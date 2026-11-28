-- The organisations that received the most US utility patents, decade by decade. The assignee is
-- the owner named on the patent at grant, after PatentsView's disambiguation has merged its
-- spellings ("INTERNATIONAL BUSINESS MACHINES CORPORATION", "IBM Corp." ...) into one assignee_id.
-- A patent with two assignees counts once for each.
SELECT decade, organization, patents
FROM
(
    SELECT intDiv(toYear(p.patent_date), 10) * 10 AS decade,
           any(a.disambig_assignee_organization) AS organization,
           count() AS patents,
           row_number() OVER (PARTITION BY decade ORDER BY patents DESC) AS rank
    FROM uspto_patents_g_assignee_disambiguated AS a
    INNER JOIN uspto_patents_g_patent AS p USING (patent_id)
    WHERE p.patent_type = 'utility' AND a.disambig_assignee_organization != ''
    GROUP BY decade, a.assignee_id
)
WHERE rank <= 5
ORDER BY decade, patents DESC;
