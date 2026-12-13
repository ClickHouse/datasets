-- Recorded production grades in the relational MRDS: by commodity and the unit the grade is in
-- (precious metals mostly in grams per tonne, base metals in weight percent).
SELECT fields['commod'] AS commodity,
       fields['grd_units'] AS grade_units,
       count() AS records,
       uniqExact(record_id) AS sites,
       round(median(toFloat64OrNull(fields['grd'])), 2) AS median_grade
FROM usgs_mrdata_records
WHERE source = 'mrds' AND file = 'Production_detail' AND fields['commod'] != '' AND fields['grd'] != ''
GROUP BY commodity, grade_units
ORDER BY records DESC
LIMIT 1000;
