-- Height distribution of buildings in Manhattan.
SELECT floor(height / 10) * 10 AS height_bucket_m, count() AS buildings FROM overture_buildings WHERE height > 0 AND lat BETWEEN 40.70 AND 40.88 AND lon BETWEEN -74.02 AND -73.91 GROUP BY height_bucket_m ORDER BY height_bucket_m;
