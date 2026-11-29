-- The mantle zoo: isotope signatures of the world's ocean islands
-- 87Sr/86Sr, 143Nd/144Nd and 206Pb/204Pb of ocean island basalts, island group by island group.
-- Each group samples a different part of the mantle: high 206Pb/204Pb (HIMU) at St Helena and
-- the Cook-Austral islands, high 87Sr/86Sr (EM2) in Samoa and the Societies, low 143Nd/144Nd (EM1)
-- at Pitcairn and Tristan da Cunha. The island group is the first part of the location path.
SELECT splitByString(' / ', location)[1] AS island_group,
       uniqExact(file, row) AS rocks,
       round(medianIf(value, quantity = 'SR87_SR86'), 5) AS sr87_sr86,
       round(medianIf(value, quantity = 'ND143_ND144'), 5) AS nd143_nd144,
       round(medianIf(value, quantity = 'PB206_PB204'), 3) AS pb206_pb204
FROM georoc_values
INNER JOIN georoc_samples USING (file, row)
WHERE georoc_values.tectonic_setting = 'OCEAN ISLAND'
  AND quantity IN ('SR87_SR86', 'ND143_ND144', 'PB206_PB204')
  AND georoc_values.material = 'WR'
GROUP BY island_group
HAVING countIf(quantity = 'PB206_PB204') >= 50
ORDER BY pb206_pb204 DESC;
