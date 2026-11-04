-- Who was in which band and when, out of the generic relationship model: an l_artist_artist row whose
-- link type is "member of band", with the dates the link carries.
SELECT
    band.name AS band,
    member.name AS member,
    lk.begin_date_year AS joined,
    lk.end_date_year AS left,
    lk.ended
FROM musicbrainz_l_artist_artist AS l
INNER JOIN musicbrainz_link AS lk ON lk.id = l.link
INNER JOIN musicbrainz_link_type AS lt ON lt.id = lk.link_type
INNER JOIN musicbrainz_artist AS member ON member.id = l.entity0
INNER JOIN musicbrainz_artist AS band ON band.id = l.entity1
WHERE lt.name = 'member of band' AND lk.begin_date_year IS NOT NULL
ORDER BY band, joined
LIMIT 1000;
