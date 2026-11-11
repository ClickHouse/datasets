-- Greenhouse gas emissions from agriculture, by country, 1990 against 2022.
--
-- FAO is the authority on this: national inventories under the climate convention do not
-- separate agriculture consistently, and the `GT` domain is the comparable series. `IPCC
-- Agriculture` is the aggregate the IPCC defines; the components beside it are enteric
-- fermentation, manure, synthetic fertiliser, rice cultivation and burning.
--
-- `Emissions (CO2eq) (AR5)` is carbon-dioxide equivalent on the Fifth Assessment Report's
-- warming potentials, in kilotonnes. The same item is also published as raw CH4 and N2O and on
-- the older AR4 potentials, in the same `value` column, which is why the element filter is
-- exact rather than a LIKE.
SELECT
    area,
    round(anyIf(value, year = 1990) / 1000) AS mt_co2e_1990,
    round(anyIf(value, year = 2022) / 1000) AS mt_co2e_2022,
    round((anyIf(value, year = 2022) / anyIf(value, year = 1990) - 1) * 100) AS change_pct
FROM faostat_observations
WHERE dataset = 'GT' AND element = 'Emissions (CO2eq) (AR5)' AND item = 'IPCC Agriculture'
  AND toUInt32OrZero(area_code) < 5000 AND area_code != '351'
GROUP BY area
HAVING mt_co2e_1990 > 0 AND mt_co2e_2022 > 0
ORDER BY mt_co2e_2022 DESC
LIMIT 25;
