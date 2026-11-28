-- One row per episode, specials included, in each show's airing order.
-- The inner query renames the show's id before the outer one defines `id` as the episode's.
SELECT
    show_id,
    JSONExtract(e.2, 'id', 'UInt32') AS id,
    e.1 AS position,
    JSONExtractString(e.2, 'url') AS url,
    JSONExtractString(e.2, 'name') AS name,
    JSONExtract(e.2, 'season', 'UInt32') AS season,
    JSONExtract(e.2, 'number', 'Nullable(UInt32)') AS number,
    JSONExtractString(e.2, 'type') AS type,
    toDate32OrNull(JSONExtractString(e.2, 'airdate')) AS airdate,
    JSONExtractString(e.2, 'airtime') AS airtime,
    parseDateTime64BestEffortOrNull(nullIf(JSONExtractString(e.2, 'airstamp'), ''), 0, 'UTC') AS airstamp,
    JSONExtract(e.2, 'runtime', 'Nullable(UInt16)') AS runtime,
    JSONExtract(e.2, 'rating', 'average', 'Nullable(Float32)') AS rating,
    JSONExtractString(e.2, 'image', 'medium') AS image_medium,
    JSONExtractString(e.2, 'image', 'original') AS image_original,
    JSONExtractString(e.2, 'summary') AS summary
FROM
(
    SELECT id AS show_id, arrayJoin(arrayZip(arrayEnumerate(a), a)) AS e
    FROM (SELECT id, JSONExtractArrayRaw(episodes) AS a FROM tvmaze_show_json FINAL)
)
