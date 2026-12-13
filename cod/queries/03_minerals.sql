-- The most studied minerals: how many structure determinations each has, over what span of years.
-- Quartz, calcite and the garnets are measured again and again, under pressure and temperature.
SELECT
    initcap(lower(mineral)) AS mineral,
    count() AS structures,
    min(year) AS first,
    max(year) AS last,
    any(formula_sum) AS formula,
    topK(2)(space_group_hm) AS space_groups,
    countIf(pressure > 101.325 * 1.5) AS under_pressure
FROM datasets.cod_structures
WHERE mineral != ''
GROUP BY mineral
ORDER BY structures DESC
LIMIT 1000;
