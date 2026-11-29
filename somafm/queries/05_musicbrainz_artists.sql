-- Where SomaFM's artists come from, by their MusicBrainz area.
--
-- SomaFM has no identifiers, so this matches on the name, and counts only names MusicBrainz holds
-- for exactly one artist rather than guessing between several.
WITH unique_names AS
(
    SELECT name, any(area) AS area
    FROM musicbrainz_artist
    GROUP BY name
    HAVING count() = 1
)
SELECT
    ifNull(a.name, '(no area)') AS area,
    uniqExact(p.artist) AS artists,
    count() AS plays
FROM somafm_plays AS p
INNER JOIN unique_names AS u ON u.name = p.artist
LEFT JOIN musicbrainz_area AS a ON a.id = u.area
GROUP BY area
ORDER BY plays DESC
LIMIT 20;
