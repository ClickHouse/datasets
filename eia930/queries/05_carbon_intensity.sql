-- Carbon intensity of each balancing authority, in tonnes of CO2 per MWh generated. EIA publishes
-- the emissions series alongside the generation ones, so this needs no emissions factors of our
-- own - it is their arithmetic, grouped.
--
-- The CO2 series need reading carefully. `fuel` carries a vocabulary of its own here:
--
--   CON   emissions consumed      = generated + imported - exported
--   IMPR  emissions imported       }  the trade terms
--   EXPR  emissions exported       }
--   COL NG OIL OTH   emissions generated from that fuel
--
-- so emissions generated is CON + EXPR - IMPR, which is what this uses. The obvious alternative -
-- adding up the four per-fuel series - gives an answer about thirty times too small, because
-- those series are sparse: PJM has 361 hours of them in 2025 against 8,760 of CON. The sum over a
-- year is then a few days of emissions divided by a year of generation.
--
-- And scope = 'ba', because EIA's thirteen regions and its US48 total live in the same `ba`
-- column and would otherwise appear as rows of their own.
SELECT ba,
       round(sum(co2) / sum(gen), 3) AS tonnes_co2_per_mwh,
       round(sum(gen) / 1e6) AS twh_generated
FROM (
    SELECT time, ba,
           sumIf(value, measure = 'CO2' AND fuel = 'CON')
         + sumIf(value, measure = 'CO2' AND fuel = 'EXPR')
         - sumIf(value, measure = 'CO2' AND fuel = 'IMPR') AS co2,
           sumIf(value, measure = 'NG'  AND fuel = '' AND subregion = '') AS gen
    FROM eia930
    WHERE scope = 'ba' AND value IS NOT NULL AND time >= '2025-01-01' AND time < '2026-01-01'
    GROUP BY time, ba
    HAVING co2 > 0 AND gen > 0
)
GROUP BY ba
HAVING twh_generated > 10
ORDER BY tonnes_co2_per_mwh;
