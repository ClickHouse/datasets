-- Everything the USGS databases know within about 5 km of a point - here Butte, Montana - across all sources.
SELECT source, file, count() AS records,
       groupUniqArray(5)(arrayFirst(x -> x != '', [fields['site_name'], fields['name'], fields['depname'], fields['site'], fields['FTR_NAME'], fields['FTR_TYPE'], fields['fac_name'], record_id])) AS examples
FROM usgs_mrdata_records
WHERE latitude BETWEEN 46.00 - 0.045 AND 46.00 + 0.045
  AND longitude BETWEEN -112.53 - 0.065 AND -112.53 + 0.065
GROUP BY source, file
ORDER BY records DESC;
