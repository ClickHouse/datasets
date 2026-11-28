-- One row per show-level cast credit, in billing order.
SELECT
    show_id,
    c.1 AS position,
    JSONExtract(c.2, 'person', 'id', 'UInt32') AS person_id,
    JSONExtractString(c.2, 'person', 'name') AS person_name,
    JSONExtract(c.2, 'character', 'id', 'Nullable(UInt32)') AS character_id,
    JSONExtractString(c.2, 'character', 'name') AS character_name,
    JSONExtractString(c.2, 'character', 'image', 'original') AS character_image_original,
    JSONExtractBool(c.2, 'self') AS self,
    JSONExtractBool(c.2, 'voice') AS voice
FROM
(
    SELECT id AS show_id, arrayJoin(arrayZip(arrayEnumerate(a), a)) AS c
    FROM (SELECT id, JSONExtractArrayRaw(show, '_embedded', 'cast') AS a FROM tvmaze_show_json FINAL)
)
