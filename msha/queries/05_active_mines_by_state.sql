-- Where America's active mines are and what they dig: active mines by state and commodity group.
-- Stone and sand and gravel - quarries for construction - far outnumber coal and metal mines,
-- and are in every state.
SELECT
    state,
    count() AS active_mines,
    countIf(primary_canvass = 'Coal') AS coal,
    countIf(primary_canvass = 'Metal') AS metal,
    countIf(primary_canvass = 'Nonmetal') AS nonmetal,
    countIf(primary_canvass = 'Stone') AS stone,
    countIf(primary_canvass = 'SandAndGravel') AS sand_and_gravel,
    sum(no_employees) AS employees
FROM datasets.msha_mines
WHERE current_mine_status = 'Active'
GROUP BY state
ORDER BY active_mines DESC
LIMIT 1000
