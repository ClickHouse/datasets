-- Does pole position matter? The share of races won from each grid slot, since grids were
-- first recorded.
SELECT res.grid_position_number AS grid,
       count() AS starts,
       countIf(res.position_number = 1) AS wins,
       round(100 * countIf(res.position_number = 1) / count(), 1) AS win_pct
FROM f1db_race_results AS res
WHERE res.grid_position_number IS NOT NULL AND res.grid_position_number BETWEEN 1 AND 24
GROUP BY grid
ORDER BY grid;
