-- The most computed materials: the structures with the most entries across all uploads.
-- NOMAD groups entries of the same structure under one material_id, whichever code computed them.
SELECT
    material_id,
    any(formula_reduced) AS formula,
    any(space_group_symbol) AS space_group,
    any(structure_name) AS structure,
    count() AS entries,
    uniqExact(upload_id) AS uploads,
    uniqExact(main_author) AS authors,
    groupUniqArray(5)(program_name) AS codes
FROM datasets.nomad_entries
WHERE material_id != ''
GROUP BY material_id
ORDER BY uploads DESC, entries DESC
LIMIT 1000;
