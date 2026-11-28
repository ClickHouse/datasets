-- One row per season.
SELECT
    show_id,
    JSONExtract(s, 'id', 'UInt32') AS id,
    JSONExtract(s, 'number', 'UInt32') AS number,
    JSONExtractString(s, 'name') AS name,
    JSONExtract(s, 'episodeOrder', 'Nullable(UInt32)') AS episode_order,
    toDate32OrNull(JSONExtractString(s, 'premiereDate')) AS premiere_date,
    toDate32OrNull(JSONExtractString(s, 'endDate')) AS end_date,
    JSONExtract(s, 'network', 'id', 'Nullable(UInt32)') AS network_id,
    JSONExtract(s, 'webChannel', 'id', 'Nullable(UInt32)') AS web_channel_id,
    JSONExtractString(s, 'image', 'original') AS image_original,
    JSONExtractString(s, 'summary') AS summary
FROM
(
    SELECT id AS show_id, arrayJoin(JSONExtractArrayRaw(show, '_embedded', 'seasons')) AS s
    FROM tvmaze_show_json FINAL
)
