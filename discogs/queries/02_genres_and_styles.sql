-- Discogs' two-level taxonomy: a dozen genres, several hundred styles beneath them. This is the pair
-- that makes it useful for classification work - the styles are specific enough to argue about.
SELECT
    g AS genre,
    s AS style,
    count() AS releases
FROM discogs_releases
ARRAY JOIN genres AS g
ARRAY JOIN styles AS s
GROUP BY genre, style
ORDER BY releases DESC
LIMIT 1000;
