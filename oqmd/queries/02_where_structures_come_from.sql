-- Where OQMD's structures come from. The ICSD (crystals someone has actually made), prototype
-- decorations (every element put on the sites of known structure types), and the research projects
-- that added hypothetical families. Few hypothetical structures turn out stable; measured ones often do.
SELECT
    source,
    count() AS materials,
    countIf(stability <= 0) AS on_hull,
    round(100 * on_hull / materials, 2) AS pct_on_hull,
    round(median(formation_energy), 3) AS median_formation_energy,
    round(avg(nelements), 2) AS avg_elements
FROM datasets.oqmd
WHERE NOT is_duplicate
GROUP BY source
ORDER BY materials DESC
LIMIT 1000;
