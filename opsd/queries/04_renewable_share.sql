-- Wind and solar as a share of load, by country and year. Not of generation — OPSD does not carry
-- total generation — so this is renewables against demand, which is the number usually quoted.
-- Wind is onshore plus offshore: some countries also report wind_generation_actual, which is their sum.
SELECT country, toYear(time) AS year,
       round(sum(wind + solar) / sum(load) * 100, 1) AS renewable_pct_of_load,
       round(sum(load) / 1e6, 1) AS twh_load
FROM (
    SELECT time, country,
           maxIf(value, variable = 'load_actual_entsoe_transparency') AS load,
           sumIf(value, variable IN ('wind_onshore_generation_actual', 'wind_offshore_generation_actual')) AS wind,
           sumIf(value, variable = 'solar_generation_actual') AS solar
    FROM opsd
    WHERE zone = ''
    GROUP BY time, country
    HAVING load > 0
)
GROUP BY country, year
HAVING twh_load > 10
ORDER BY renewable_pct_of_load DESC;
