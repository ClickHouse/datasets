-- Carbon intensity of each balancing authority, in tonnes of CO2 per MWh generated. EIA publishes
-- the emissions series alongside the generation ones, so this needs no emissions factors of our
-- own - it is their arithmetic, grouped.
SELECT ba,
       round(sum(co2) / sum(gen), 3) AS tonnes_co2_per_mwh,
       round(sum(gen) / 1e6) AS twh_generated
FROM (
    SELECT time, ba,
           sumIf(value, measure = 'CO2' AND fuel = 'EM') AS co2,
           sumIf(value, measure = 'NG'  AND fuel = '')   AS gen
    FROM eia930
    WHERE value IS NOT NULL AND time >= '2025-01-01' AND time < '2026-01-01'
    GROUP BY time, ba
)
GROUP BY ba
HAVING twh_generated > 10 AND sum(co2) > 0
ORDER BY tonnes_co2_per_mwh;
