-- Where the artists are from, and what kind of act each country records: `type` separates people from
-- groups, orchestras and choirs.
SELECT
    ar.name AS area,
    count() AS artists,
    round(countIf(t.name = 'Group') / count(), 3) AS group_share,
    round(countIf(a.ended) / count(), 3) AS no_longer_active
FROM musicbrainz_artist AS a
INNER JOIN musicbrainz_area AS ar ON ar.id = a.area
LEFT JOIN musicbrainz_artist_type AS t ON t.id = a.type
GROUP BY area
ORDER BY artists DESC
LIMIT 1000;
