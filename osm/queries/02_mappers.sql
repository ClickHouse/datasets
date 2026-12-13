-- The most prolific mappers by number of current nodes.
SELECT user, count() AS nodes, min(timestamp) AS first, max(timestamp) AS last FROM osm_nodes_sample10 GROUP BY user ORDER BY nodes DESC LIMIT 1000;
