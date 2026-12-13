-- The books scanned at the most libraries.
--
-- Libraries contributed their shelves independently, so a title held everywhere was scanned
-- everywhere. The OCLC number ties the copies together where the contributing catalogues agree on
-- it. Ranked by distinct contributing libraries rather than by volumes, because a multi-volume set
-- from one library would otherwise win: a single OCLC number can cover a hundred volumes.
SELECT
    oclc_num[1] AS oclc,
    uniqExact(content_provider_code) AS libraries,
    count() AS volumes,
    any(title) AS title,
    any(author) AS author,
    min(rights_date_used) AS year,
    any(access) AS access
FROM hathitrust_volumes
WHERE bib_fmt = 'BK' AND notEmpty(oclc_num)
GROUP BY oclc
ORDER BY libraries DESC, volumes DESC
LIMIT 1000;
