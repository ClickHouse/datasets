-- One day of plays, from the pages of plays/search.json that abc_radio_fetch_day saved.
--
-- Each page is one JSON object, {"total", "offset", "limit", "items": [...]}, so the files are read
-- as JSONAsString - one row per page - and the items are unrolled here. Every field is pulled out
-- by name with JSONExtract rather than through a typed schema, because the API both leaves keys
-- out and sets them to null (`countdown` exists only on recordings that placed in a countdown,
-- `release` is null for about one play in six), and a schema-driven reader would turn either into
-- a default without saying so. Here each default is a choice written next to the field it affects.
--
-- `{pages}` is the glob of page files, substituted by the loader.
SELECT
    JSONExtractString(item, 'arid')                                       AS play_id,
    parseDateTimeBestEffort(JSONExtractString(item, 'played_time'), 'UTC') AS played_time,
    JSONExtractString(item, 'service_id')                                 AS station,
    JSONExtractString(rec, 'arid')                                        AS recording_id,
    JSONExtractString(rec, 'title')                                       AS title,
    JSONExtractString(item, 'summary', 'artist')                          AS artist,
    JSONExtract(rec, 'duration', 'Nullable(UInt32)')                      AS duration,
    JSONExtractString(rec, 'metadata')                                    AS version,
    arrayMap(a -> JSONExtractString(a, 'arid'), arts)                     AS artist_ids,
    arrayMap(a -> JSONExtractString(a, 'name'), arts)                     AS artist_names,
    arrayMap(a -> JSONExtractString(a, 'type'), arts)                     AS artist_types,
    arrayMap(a -> JSONExtractString(a, 'role'), arts)                     AS artist_roles,
    arrayMap(a -> JSONExtract(a, 'is_australian', 'Nullable(Bool)'), arts) AS artist_is_australian,
    JSONExtractString(rel, 'arid')                                        AS release_id,
    JSONExtractString(rel, 'title')                                       AS release_title,
    JSONExtractString(rel, 'format')                                      AS release_format,
    toUInt16OrNull(JSONExtractString(rel, 'release_year'))                AS release_year,
    JSONExtractString(rel, 'record_label')                                AS record_label,
    JSONExtractString(rel, 'release_album_id')                            AS catalogue_number,
    arrayMap(r -> JSONExtractString(r, 'arid'), JSONExtractArrayRaw(rec, 'releases')) AS release_ids,
    JSONExtractString(rec, 'countdown', 'title')                          AS countdown,
    JSONExtract(rec, 'countdown', 'count', 'Nullable(UInt16)')            AS countdown_position
FROM
(
    SELECT
        item,
        JSONExtractRaw(item, 'recording')       AS rec,
        JSONExtractRaw(item, 'release')         AS rel,
        JSONExtractArrayRaw(rec, 'artists')     AS arts
    FROM file('{pages}', JSONAsString)
    ARRAY JOIN JSONExtractArrayRaw(json, 'items') AS item
)
