-- Position reports per day and source (use the 1% sample for speed).
SELECT date, data_source, count() * 100 AS positions_estimate FROM planes_sample100 WHERE date >= today() - 60 GROUP BY date, data_source ORDER BY date, data_source
FORMAT Chart;
