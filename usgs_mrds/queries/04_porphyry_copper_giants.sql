-- The largest porphyry copper deposits in the world, from the USGS grade-and-tonnage compilation
-- (OFR 2008-1155), with contained copper computed from tonnage and grade.
SELECT replaceRegexpAll(fields['depname'], '\s+', ' ') AS deposit, fields['country'] AS country,
       round(toFloat64OrZero(fields['oreton'])) AS ore_mt,
       toFloat64OrZero(fields['cugrd']) AS cu_pct,
       round(toFloat64OrZero(fields['oreton']) * toFloat64OrZero(fields['cugrd']) / 100, 1) AS contained_cu_mt,
       fields['agemy'] AS age_ma
FROM usgs_mrdata_records
WHERE source = 'porcu' AND file = 'main'
ORDER BY contained_cu_mt DESC
LIMIT 1000;
