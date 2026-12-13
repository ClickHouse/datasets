-- The papers behind GEOROC: which contributed the most analyses
-- Every row of GEOROC cites the papers its values come from; georoc_references has the full
-- reference text, with the DOI and year pulled out of it.
SELECT r.id,
       r.year,
       count() AS rows,
       uniqExact(s.compilation) AS compilations,
       substring(r.reference, 1, 120) AS reference,
       r.doi
FROM georoc_samples AS s
ARRAY JOIN s.citations AS ref_id
INNER JOIN georoc_references AS r ON r.id = ref_id
GROUP BY r.id, r.year, r.reference, r.doi
ORDER BY rows DESC
LIMIT 1000;
