-- The geospatial sample: shipwrecks by the depth they lie at and how they were found.
SELECT
    data.feature_type::String AS feature,
    data.depth::String AS depth,
    count() AS wrecks
FROM mongodb_samples
WHERE collection = 'shipwrecks'
GROUP BY feature, depth
ORDER BY wrecks DESC
LIMIT 20;
