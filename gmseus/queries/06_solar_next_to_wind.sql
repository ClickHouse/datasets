-- Solar and wind side by side: installed capacity by state, from GM-SEUS and the US Wind Turbine Database.
-- Solar is DC (panel) capacity and wind is AC, so solar looks about a quarter larger than what it delivers.
SELECT state,
       round(sum(solar), 2) AS solar_gw_dc,
       round(sum(solar_ac), 2) AS solar_gw_ac,
       round(sum(wind), 2) AS wind_gw
FROM
(
    SELECT state, capacity_mw_dc / 1000 AS solar, capacity_mw_ac / 1000 AS solar_ac, 0 AS wind FROM gmseus_projects
    UNION ALL
    SELECT state, 0, 0, ifNull(turbine_capacity_kw, 0) / 1e6 FROM us_wind_turbines
)
GROUP BY state
ORDER BY solar_gw_dc + wind_gw DESC;
