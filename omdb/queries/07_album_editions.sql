-- Albums that exist in several editions - the deluxe, the remaster, the anniversary reissue - found
-- through the relation table that ties them back to the album they extend.
SELECT
    base.title AS album,
    count() AS editions,
    any(base.year) AS year,
    groupArray(4)(rel.title) AS some_of_them
FROM omdb_album_relation AS r
INNER JOIN omdb_albums AS base ON base.id = r.baseid
INNER JOIN omdb_albums AS rel ON rel.id = r.relatedid
GROUP BY base.id, base.title
ORDER BY editions DESC
LIMIT 1000;
