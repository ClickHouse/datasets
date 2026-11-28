-- One row per network or web channel that a show or a season is on. `shows` counts shows whose
-- own network or web channel it is, not shows with a season there.
SELECT
    kind,
    nid AS id,
    JSONExtractString(o, 'name') AS name,
    JSONExtractString(o, 'country', 'code') AS country_code,
    JSONExtractString(o, 'country', 'name') AS country_name,
    JSONExtractString(o, 'country', 'timezone') AS timezone,
    JSONExtractString(o, 'officialSite') AS official_site,
    shows
FROM
(
    SELECT kind, JSONExtract(obj, 'id', 'UInt32') AS nid, any(obj) AS o,
           uniqExactIf(show_id, from_show) AS shows
    FROM
    (
        SELECT id AS show_id, k.1 AS kind, k.2 AS obj, k.3 AS from_show
        FROM tvmaze_show_json FINAL
        ARRAY JOIN arrayConcat(
            [('network', JSONExtractRaw(show, 'network'), true),
             ('web_channel', JSONExtractRaw(show, 'webChannel'), true)],
            arrayMap(s -> ('network', JSONExtractRaw(s, 'network'), false), JSONExtractArrayRaw(show, '_embedded', 'seasons')),
            arrayMap(s -> ('web_channel', JSONExtractRaw(s, 'webChannel'), false), JSONExtractArrayRaw(show, '_embedded', 'seasons'))
        ) AS k
    )
    WHERE obj NOT IN ('', 'null')
    GROUP BY kind, nid
)
