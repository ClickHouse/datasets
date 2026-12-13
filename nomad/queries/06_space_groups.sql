-- The space groups computed materials fall into, by crystal system.
-- A handful of high-symmetry groups (Fm-3m, Pm-3m, P6_3/mmc) dominate: databases enumerate prototypes.
SELECT
    crystal_system,
    space_group_number,
    any(space_group_symbol) AS symbol,
    count() AS entries,
    uniqExact(material_id) AS materials,
    round(100 * count() / sum(count()) OVER (), 2) AS pct
FROM datasets.nomad_entries
WHERE space_group_number IS NOT NULL
GROUP BY crystal_system, space_group_number
ORDER BY entries DESC
LIMIT 1000;
