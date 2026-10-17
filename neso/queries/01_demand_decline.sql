-- British electricity demand peaked in 2005 and has fallen by about a third since. Deindustrial-
-- isation, efficient lighting, better appliances - and, from about 2012, solar panels on roofs
-- that the system operator cannot see, which show up here as demand that did not happen.
--
-- ND is what was metered on the transmission system. Adding the embedded estimates back gives
-- something much closer to what the country actually consumed, and the gap between the two
-- columns is the rise of distributed generation.
SELECT toYear(time) AS year,
       round(avgIf(value, series = 'ND') / 1000, 2) AS metered_gw,
       round((avgIf(value, series = 'ND')
            + avgIf(value, series = 'EMBEDDED_SOLAR_GENERATION')
            + avgIf(value, series = 'EMBEDDED_WIND_GENERATION')) / 1000, 2) AS incl_embedded_gw,
       round(avgIf(value, series = 'EMBEDDED_SOLAR_CAPACITY') / 1000, 2) AS embedded_solar_capacity_gw
FROM neso_demand
WHERE series IN ('ND', 'EMBEDDED_SOLAR_GENERATION', 'EMBEDDED_WIND_GENERATION', 'EMBEDDED_SOLAR_CAPACITY')
GROUP BY year
ORDER BY year;
