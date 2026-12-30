-- What each German control area runs on: the share of every technology in the generation of 2025.
SELECT region,
       series AS technology,
       round(sum(value) / 1e6, 1) AS twh,
       round(100 * sum(value) / sum(sum(value)) OVER (PARTITION BY region), 1) AS percent
FROM smard FINAL
WHERE category = 'actual_generation' AND scope = 'control_area'
  AND region IN ('50Hertz', 'Amprion', 'TenneT', 'TransnetBW')
  AND toYear(time, 'Europe/Berlin') = 2025
GROUP BY region, technology
ORDER BY region, twh DESC;
