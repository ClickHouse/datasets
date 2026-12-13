-- What medicine was thinking about. Each MeSH heading as a share of the citations indexed that
-- year, so the answer is not simply "everything grew".
SELECT term,
       countIf(year = 2005) AS in_2005,
       countIf(year = 2015) AS in_2015,
       countIf(year = 2023) AS in_2023
FROM (
    SELECT toYear(pub_date) AS year, arrayJoin(mesh.term) AS term
    FROM pubmed FINAL
    WHERE deleted = 0 AND status = 'MEDLINE' AND toYear(pub_date) IN (2005, 2015, 2023))
GROUP BY term
HAVING in_2023 > 2000
ORDER BY in_2023 / greatest(in_2005, 1) DESC
LIMIT 1000;
