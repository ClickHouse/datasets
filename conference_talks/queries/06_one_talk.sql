-- One talk in order: what was said, and the slides as they came up.
WITH (SELECT talk_id FROM conference_talks WHERE sentences > 0 AND slides > 0 ORDER BY views DESC, talk_id LIMIT 1) AS id
SELECT start, kind, text
FROM
(
    SELECT start, 'said' AS kind, text FROM conference_talks_speech WHERE talk_id = id
    UNION ALL
    SELECT start, 'slide' AS kind, text FROM conference_talks_slides WHERE talk_id = id
)
ORDER BY start, kind
LIMIT 1000;
