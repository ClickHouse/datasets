-- Vehicles entering Manhattan's congestion relief zone, per week since tolling began on 2025-01-05. Entries by the untolled FDR Drive and West Side Highway are counted apart.
SELECT
    toll_week,
    sum(crz_entries) AS tolled_entries,
    sum(excluded_roadway_entries) AS excluded_roadway_entries,
    round(100 * sumIf(crz_entries, vehicle_class LIKE '1 -%') / tolled_entries, 1) AS cars_pct
FROM mta_congestion_zone_entries
GROUP BY toll_week
ORDER BY toll_week
FORMAT Chart
SETTINGS chart_y = 'tolled_entries, excluded_roadway_entries';
