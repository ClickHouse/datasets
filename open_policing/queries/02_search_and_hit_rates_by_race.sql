-- The outcome test, the project's central analysis: how often drivers of each race are searched,
-- and how often a search finds anything.
--
-- If officers searched every group on the same evidence, the share of searches that find
-- contraband (the hit rate) would be about the same for every group. A lower hit rate for one
-- group suggests a lower bar for searching it. Across the state patrols that record both
-- searches and contraband, black and hispanic drivers are searched more often and found with
-- contraband less often than white drivers - the finding of Pierson et al. (2020).
--
-- Only locations whose files have all three columns take part, and only vehicular stops.
SELECT
    subject_race,
    count() AS stops,
    countIf(search_conducted) AS searches,
    round(searches / stops, 4) AS search_rate,
    round(countIf(contraband_found) / searches, 3) AS hit_rate
FROM open_policing_stops
WHERE location_id IN (
        SELECT location_id FROM open_policing_files
        WHERE hasAll(columns, ['subject_race', 'search_conducted', 'contraband_found']) AND location_id LIKE '%statewide')
  AND type = 'vehicular'
  AND subject_race IN ('white', 'black', 'hispanic', 'asian/pacific islander')
GROUP BY subject_race
ORDER BY stops DESC;
