-- Growth of the map: node versions created per year (from the history table).
SELECT toYear(timestamp) AS year, count() AS node_versions, uniq(uid) AS contributors FROM osm_nodes_history GROUP BY year ORDER BY year;
