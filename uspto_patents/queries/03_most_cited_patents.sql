-- The most cited US patents: how many later US patents list each one among their references.
-- citation_category separates the examiner's citations from the applicant's from 2001 on, when
-- the USPTO began printing the distinction.
SELECT c.citation_patent_id AS patent_id,
       count() AS cited_by,
       countIf(c.citation_category = 'cited by examiner') AS by_examiner,
       any(p.patent_date) AS granted,
       any(p.patent_title) AS title
FROM uspto_patents_g_us_patent_citation AS c
LEFT JOIN uspto_patents_g_patent AS p ON p.patent_id = c.citation_patent_id
GROUP BY c.citation_patent_id
ORDER BY cited_by DESC
LIMIT 1000;
