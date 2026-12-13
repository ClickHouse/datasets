-- What the USGS topographic maps mark as mine features, state by state: prospect pits, adits, shafts, quarries.
SELECT fields['STATE'] AS state,
       count() AS features,
       countIf(fields['FTR_TYPE'] = 'Prospect Pit') AS prospect_pits,
       countIf(fields['FTR_TYPE'] IN ('Adit', 'Mine Shaft', 'Shaft')) AS adits_and_shafts,
       countIf(fields['FTR_TYPE'] LIKE '%Quarry%' OR fields['FTR_TYPE'] LIKE '%Pit%') AS pits_and_quarries
FROM usgs_mrdata_records
WHERE source = 'usmin_topo'
GROUP BY state
ORDER BY features DESC
LIMIT 1000;
