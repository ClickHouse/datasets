-- Stops by hour of the day, and the share of drivers stopped who were black, in the cities that
-- record the time of the stop and the driver's race.
--
-- This is the raw material of the "veil of darkness" test: after dark officers can see less of
-- who is driving, so if the share of black drivers among those stopped falls once it is dark (at
-- the same clock time, comparing before and after the change to daylight saving), race was
-- shaping who got stopped in daylight. Doing the test properly needs sunset times per date and
-- place; this shows the hourly shape it starts from.
SELECT
    toUInt8(substring(time, 1, 2)) AS hour,
    count() AS stops,
    round(countIf(subject_race = 'black') / count(), 3) AS black_share,
    bar(stops, 0, max(stops) OVER (), 40) AS chart
FROM open_policing_stops
WHERE location_id IN (
        SELECT location_id FROM open_policing_files
        WHERE hasAll(columns, ['time', 'subject_race']) AND location_id NOT LIKE '%statewide')
  AND type = 'vehicular' AND time != '' AND subject_race != ''
GROUP BY hour
ORDER BY hour;
