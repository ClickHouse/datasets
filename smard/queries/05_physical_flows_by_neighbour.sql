-- Who Germany trades electricity with: physical flows by neighbour and year, in TWh. Imports are negative.
SELECT partner,
       toYear(time, 'Europe/Berlin') AS year,
       round(sumIf(value, series = 'export') / 1e6, 1) AS exported_twh,
       round(sumIf(value, series = 'import') / 1e6, 1) AS imported_twh,
       round(sum(value) / 1e6, 1) AS net_twh
FROM smard FINAL
WHERE category = 'cross_border_physical_flows' AND region = 'DE' AND partner != ''
GROUP BY partner, year
ORDER BY partner, year;
