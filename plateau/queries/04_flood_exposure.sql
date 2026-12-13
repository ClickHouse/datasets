-- Where the worst river flood would put water above the first floor, by municipality.
--
-- "Above the first floor" is an expected depth of 3 m or more.
--
-- plateau_building_risks has a row per building per river per scenario, so buildings are
-- counted distinctly. Scale code 2 is L2, the "maximum assumed" flood Japanese hazard maps have
-- shown since 2015; L1 is the planned-for one. Grouped by dataset - one municipality - rather
-- than by `city`, which names the ward in cities that have them.
SELECT d.title AS municipality,
       r.buildings_over_3m,
       d.buildings,
       round(r.buildings_over_3m / d.buildings * 100, 1) AS pct
FROM
(
    SELECT dataset_id, uniqExact(gml_id) AS buildings_over_3m
    FROM plateau_building_risks
    WHERE hazard = 'flooding' AND scale_code = '2' AND depth >= 3
    GROUP BY dataset_id
) AS r
INNER JOIN plateau_datasets AS d USING (dataset_id)
ORDER BY r.buildings_over_3m DESC
LIMIT 1000;
