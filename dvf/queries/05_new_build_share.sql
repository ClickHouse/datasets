-- Where France builds: the share of home sales that are off-plan, by department. A VEFA (vente en l'état futur d'achèvement) is a home bought before it is built, so its share is a measure of new construction.
--
-- Off-plan sales are counted by their nature alone, because most of them describe no building:
-- 263,106 of 381,453 VEFA sales list only land and lots, the flat not existing yet. They are set
-- against ordinary sales that include a house or a flat. Departments with at least 5,000 such sales
-- over the window.
SELECT
    department,
    countIf(nature = 'Vente') AS resales,
    countIf(nature != 'Vente') AS off_plan,
    round(100 * off_plan / count(), 1) AS off_plan_pct,
    bar(off_plan_pct, 0, 30, 40) AS chart
FROM
(
    SELECT any(code_departement) AS department, any(nature_mutation) AS nature
    FROM dvf
    WHERE nature_mutation IN ('Vente', 'Vente en l''état futur d''achèvement')
    GROUP BY id_mutation
    HAVING nature != 'Vente' OR countIf(code_type_local IN (1, 2)) > 0
)
GROUP BY department
HAVING count() >= 5000
ORDER BY off_plan_pct DESC
LIMIT 1000;
