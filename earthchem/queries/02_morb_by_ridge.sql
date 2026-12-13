-- Mid-ocean ridge basalt glass, ridge by ridge: the average major-element composition
-- Each spreading centre a glass analysis is tagged with, and the mean of its major oxides. Fast
-- ridges (East Pacific Rise) erupt more evolved, iron-rich lava than slow ones (Mid-Atlantic,
-- Southwest Indian): the difference shows in total FeO and MgO. Display values, in wt%.
WITH glass AS
(
    SELECT batch_id, f.name AS ridge
    FROM earthchem_analyses
    ARRAY JOIN geo_features AS f
    WHERE analyzed_material = 'GLASS' AND f.type = 'SPREADING_CENTER'
)
SELECT ridge,
       uniqExact(batch_id) AS analyses,
       round(avgIf(display_value, variable = 'SiO2'), 2) AS SiO2,
       round(avgIf(display_value, variable = 'TiO2'), 2) AS TiO2,
       round(avgIf(display_value, variable = 'Al2O3'), 2) AS Al2O3,
       round(avgIf(display_value, variable IN ('FeOT', 'FeO')), 2) AS FeO_total,
       round(avgIf(display_value, variable = 'MgO'), 2) AS MgO,
       round(avgIf(display_value, variable = 'Na2O'), 2) AS Na2O
FROM earthchem_values
INNER JOIN glass USING (batch_id)
WHERE variable_group = 'MAJ' AND display_unit = 'wt%'
GROUP BY ridge
HAVING analyses >= 200
ORDER BY analyses DESC
LIMIT 1000;
