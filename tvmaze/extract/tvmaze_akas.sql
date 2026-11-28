-- One row per alternate title.
SELECT
    show_id,
    JSONExtractString(a, 'name') AS name,
    JSONExtractString(a, 'country', 'code') AS country_code,
    JSONExtractString(a, 'country', 'name') AS country_name
FROM
(
    SELECT id AS show_id, arrayJoin(JSONExtractArrayRaw(show, '_embedded', 'akas')) AS a
    FROM tvmaze_show_json FINAL
)
