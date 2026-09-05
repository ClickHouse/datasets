-- How many people live at each latitude band.
SELECT floor(lat / 5) * 5 AS latitude_band, round(sum(population) / 1e6, 1) AS million_people, bar(million_people, 0, 1500, 50) FROM kontur_population GROUP BY latitude_band ORDER BY latitude_band;
