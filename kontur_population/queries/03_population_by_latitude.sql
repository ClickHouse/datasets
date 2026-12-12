-- How many people live at each latitude band.
SELECT floor(lat / 5) * 5 AS latitude_band, round(sum(population) / 1e6, 1) AS million_people FROM kontur_population GROUP BY latitude_band ORDER BY latitude_band
FORMAT Chart
SETTINGS chart_type = 'bar';
