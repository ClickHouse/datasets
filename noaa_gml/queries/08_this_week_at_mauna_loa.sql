-- GML's weekly bulletin: the latest weeks at Mauna Loa against the same week one and ten years
-- earlier, and against the pre-industrial level.
SELECT week, average, ndays, one_year_ago, round(average - one_year_ago, 2) AS in_a_year,
       ten_years_ago, round(average - ten_years_ago, 2) AS in_ten_years, increase_since_1800
FROM noaa_gml_weekly
ORDER BY week DESC
LIMIT 1000;
