-- When the buildings of Kyoto were built, by decade.
--
-- Kyoto city records a construction year for about 80% of its buildings; Tokyo's wards record
-- none at all, and neither does any municipality over 300,000 buildings, so this is the big city
-- where the question can be asked. Kyoto was spared the wartime bombing that levelled most
-- Japanese cities, and its prewar townhouses show: about 40,000 buildings from before 1945,
-- peaking in the 1920s, then the gap of the war years. The earliest years are recorded
-- estimates; the oldest is 1603.
SELECT intDiv(year_of_construction, 10) * 10 AS decade,
       count() AS buildings,
       bar(buildings, 0, 75000, 40) AS chart
FROM plateau_buildings
WHERE city_code LIKE '261%' AND year_of_construction BETWEEN 1600 AND 2026
GROUP BY decade
ORDER BY decade;
