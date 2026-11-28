-- Every location, its years, its stops, and which of the key columns its agency provided. A column
-- the agency did not provide is empty for all of that location's stops, so this is the table to
-- read before comparing two locations.
SELECT
    f.location_id,
    f.release,
    min(s.date) AS first_stop,
    max(s.date) AS last_stop,
    f.source_rows AS stops,
    has(f.columns, 'subject_race') AS race,
    has(f.columns, 'search_conducted') AS searches,
    has(f.columns, 'contraband_found') AS contraband,
    has(f.columns, 'time') AS time_of_day,
    has(f.columns, 'lat') AS coordinates,
    length(arrayFilter(c -> startsWith(c, 'raw_'), f.columns)) AS raw_columns
FROM open_policing_files AS f
LEFT JOIN open_policing_stops AS s ON s.location_id = f.location_id
GROUP BY ALL
ORDER BY stops DESC;
