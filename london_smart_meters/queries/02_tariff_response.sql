-- Did households move load when you charged them more? This is the question the trial was built
-- to answer, and it is one join.
--
-- The time-of-use arm saw Low, Normal or High prices announced a day ahead; the flat-rate arm saw
-- the same half hours at the same price all year. The flat-rate column is therefore the control:
-- whatever happened to it in a High half hour was the weather and the time of day, not the price.
SELECT t.level AS price_band,
       count() AS half_hours,
       round(avgIf(m.kwh, m.tariff = 'ToU'), 4) AS tou_kwh,
       round(avgIf(m.kwh, m.tariff = 'Std'), 4) AS flat_rate_kwh,
       round(100 * (avgIf(m.kwh, m.tariff = 'ToU') / avgIf(m.kwh, m.tariff = 'Std') - 1), 1) AS tou_vs_control_pct
FROM london_smart_meters m
INNER JOIN london_smart_meters_tariff t ON t.time = m.time
WHERE m.kwh IS NOT NULL
GROUP BY price_band
ORDER BY tou_vs_control_pct;
