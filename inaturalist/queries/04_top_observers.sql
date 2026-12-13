-- The most active observers and how many species they have seen.
SELECT observer_id, count() AS observations, uniq(taxon_id) AS taxa FROM inaturalist_observations GROUP BY observer_id ORDER BY observations DESC LIMIT 1000;
