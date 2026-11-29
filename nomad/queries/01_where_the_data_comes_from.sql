-- Where NOMAD's 19 million entries come from: the big mirrored databases against everyone else.
-- AFLOW, Alexandria (uploaded by Miguel Marques), OQMD and the Materials Project are a few uploads
-- of millions of entries each; the long tail is thousands of research groups' own calculations.
WITH big AS (
    SELECT origin FROM datasets.nomad_entries GROUP BY origin HAVING count() > 500000
)
SELECT
    if(origin IN big, origin, 'everyone else') AS source,
    count() AS entries,
    uniqExact(upload_id) AS uploads,
    uniqExact(main_author) AS uploaders,
    uniqExact(material_id) AS materials,
    min(toYear(upload_create_time)) AS first_year,
    max(toYear(upload_create_time)) AS last_year
FROM datasets.nomad_entries
GROUP BY source
ORDER BY entries DESC;
