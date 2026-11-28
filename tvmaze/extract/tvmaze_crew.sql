-- One row per show-level crew credit, in TVmaze's order.
SELECT
    show_id,
    c.1 AS position,
    JSONExtractString(c.2, 'type') AS type,
    JSONExtract(c.2, 'person', 'id', 'UInt32') AS person_id,
    JSONExtractString(c.2, 'person', 'name') AS person_name
FROM
(
    SELECT id AS show_id, arrayJoin(arrayZip(arrayEnumerate(a), a)) AS c
    FROM (SELECT id, JSONExtractArrayRaw(show, '_embedded', 'crew') AS a FROM tvmaze_show_json FINAL)
)
