-- The two capacity columns are in different units, and this is what that looks like.
--
-- turbine_capacity_kw is kilowatts; project_capacity_mw is megawatts and is repeated on every
-- turbine of the project. For the ten largest wind farms: the right answer, the answer from
-- summing the project column over turbines, and the factor between them.
SELECT project_name,
       state,
       count() AS turbines,
       round(sum(turbine_capacity_kw) / 1000, 1) AS correct_mw,
       round(any(project_capacity_mw), 1) AS project_mw_as_published,
       round(sum(project_capacity_mw), 1) AS wrong_if_you_sum_it,
       round(sum(project_capacity_mw) / nullIf(any(project_capacity_mw), 0), 0) AS overcount
FROM us_wind_turbines
WHERE project_capacity_mw > 0 AND turbine_capacity_kw IS NOT NULL
GROUP BY project_name, state
ORDER BY correct_mw DESC
LIMIT 10;
