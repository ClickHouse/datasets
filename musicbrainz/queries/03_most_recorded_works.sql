-- Standards: the compositions with the most distinct recordings. `work` is the composition and
-- `recording` a performance of it, joined through the relationship table rather than by title, so
-- "Summertime" the Gershwin aria is not confused with every other song of that name.
SELECT
    w.name AS work,
    t.name AS type,
    uniqExact(l.entity0) AS recordings,
    uniqExact(n.artist) AS artists
FROM musicbrainz_l_recording_work AS l
INNER JOIN musicbrainz_work AS w ON w.id = l.entity1
LEFT JOIN musicbrainz_work_type AS t ON t.id = w.type
LEFT JOIN musicbrainz_recording AS r ON r.id = l.entity0
LEFT JOIN musicbrainz_artist_credit_name AS n ON n.artist_credit = r.artist_credit
GROUP BY work, type
ORDER BY recordings DESC
LIMIT 1000;
