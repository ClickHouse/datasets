-- One institution's output and reach, through its authorships. `lineage` rather than `id` on the
-- institution side, so that a university system counts its hospitals and institutes too.
WITH (SELECT id FROM openalex_institutions WHERE ror = '042nb2s44') AS mit   -- MIT
SELECT w.publication_year AS year,
       uniqExact(a.work_id) AS works,
       round(avg(w.fwci), 2) AS mean_fwci,
       round(countIf(w.is_oa) / count(), 3) AS oa_share
FROM openalex_authorships AS a
JOIN openalex_works AS w ON w.id = a.work_id
WHERE has(a.institution_ids, mit) AND w.publication_year BETWEEN 2010 AND 2024
GROUP BY year
ORDER BY year;
