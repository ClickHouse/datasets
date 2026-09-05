-- Fire detections per country and year.
SELECT country, toYear(acq_date) AS year, count() AS detections, round(sum(frp)) AS total_frp_mw FROM firms GROUP BY country, year ORDER BY country, year;
