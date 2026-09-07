-- The identifiers collectors actually use to tell two pressings apart: the barcode, and the matrix or
-- runout etched into the dead wax.
SELECT
    i.1 AS type,
    count() AS occurrences,
    uniqExact(id) AS releases,
    round(count() / uniqExact(id), 2) AS per_release
FROM discogs_releases
ARRAY JOIN identifiers AS i
GROUP BY type
ORDER BY occurrences DESC
LIMIT 20;
