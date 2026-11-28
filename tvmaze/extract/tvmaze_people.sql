-- One row per person credited in any show's cast or crew. The same person is embedded once per
-- credit, possibly fetched on different days; the copy with the newest `updated` wins.
SELECT
    pid AS id,
    JSONExtractString(p, 'url') AS url,
    JSONExtractString(p, 'name') AS name,
    JSONExtractString(p, 'country', 'code') AS country_code,
    toDate32OrNull(JSONExtractString(p, 'birthday')) AS birthday,
    toDate32OrNull(JSONExtractString(p, 'deathday')) AS deathday,
    JSONExtractString(p, 'gender') AS gender,
    JSONExtractString(p, 'image', 'medium') AS image_medium,
    JSONExtractString(p, 'image', 'original') AS image_original,
    cast_credits,
    crew_credits,
    toDateTime(p_updated, 'UTC') AS updated
FROM
(
    SELECT
        JSONExtract(person, 'id', 'UInt32') AS pid,
        argMax(person, JSONExtract(person, 'updated', 'UInt32')) AS p,
        max(JSONExtract(person, 'updated', 'UInt32')) AS p_updated,
        countIf(kind = 'cast') AS cast_credits,
        countIf(kind = 'crew') AS crew_credits
    FROM
    (
        SELECT 'cast' AS kind, JSONExtractRaw(arrayJoin(JSONExtractArrayRaw(show, '_embedded', 'cast')), 'person') AS person
        FROM tvmaze_show_json FINAL
        UNION ALL
        SELECT 'crew' AS kind, JSONExtractRaw(arrayJoin(JSONExtractArrayRaw(show, '_embedded', 'crew')), 'person') AS person
        FROM tvmaze_show_json FINAL
    )
    GROUP BY pid
)
