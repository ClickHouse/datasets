-- Settlement-free peering against paid transit, over twenty-eight years of inference.
SELECT toStartOfYear(snapshot_date) AS year,
       countIf(relationship = 0) AS peer_edges,
       countIf(relationship = -1) AS transit_edges,
       round(countIf(relationship = 0) / count(), 3) AS peer_share
FROM caida_as_relationships
WHERE serial = 1 GROUP BY year ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'peer_edges, transit_edges';
