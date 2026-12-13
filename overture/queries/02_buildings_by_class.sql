-- Building classes.
SELECT class, count() * 10 AS buildings_estimate FROM overture_buildings_sample10 GROUP BY class ORDER BY buildings_estimate DESC LIMIT 1000;
