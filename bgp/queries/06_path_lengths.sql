-- How far apart the internet is, and how that changed. AS_SET members are flattened into the
-- path, so this is an approximate hop count - deliberately, since the alternative is to drop them.
SELECT toStartOfYear(snapshot_time) AS year,
       round(avg(length(as_path)), 2) AS mean_path_length,
       quantileExact(0.5)(length(as_path)) AS median,
       max(length(as_path)) AS longest
FROM bgp_ribs
WHERE collector = 'route-views2' AND toDayOfYear(snapshot_time) = 1
GROUP BY year ORDER BY year;
