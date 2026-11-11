-- Structured Data on Commons statements, out of the mediainfo JSON dump.
--
-- A mediainfo entity's id is `M` followed by the Commons page id, so the join key to every
-- other table in this dataset falls out of the id with one substring. The statements object is
-- flattened exactly as Wikidata's claims object is - see wikidata/extract/claims.sql - so
-- `statement` means the same thing in both.
SELECT property, page_id, statement, rank, datatype, snaktype, value_type, value,
       amount, unit, lower_bound, upper_bound, time_precision, calendar,
       latitude, longitude, coord_precision, globe, language
FROM (
    SELECT
        page_id,
        toUInt16(n) AS statement,
        ps.1 AS property,
        JSONExtractString(ps.2, 'rank') AS rank,
        JSONExtractRaw(ps.2, 'mainsnak') AS snak,
    JSONExtractString(snak, 'datatype')                       AS datatype,
    JSONExtractString(snak, 'snaktype')                       AS snaktype,
    JSONExtractString(snak, 'datavalue', 'type')              AS value_type,
    JSONExtractRaw(snak, 'datavalue', 'value')                AS raw,
    multiIf(value_type = 'wikibase-entityid', JSONExtractString(raw, 'id'),
            value_type = 'string',            JSONExtractString(snak, 'datavalue', 'value'),
            value_type = 'monolingualtext',   JSONExtractString(raw, 'text'),
            value_type = 'quantity',          JSONExtractString(raw, 'amount'),
            value_type = 'time',              JSONExtractString(raw, 'time'),
            '')                                               AS value,
    if(value_type = 'quantity', toFloat64OrNull(JSONExtractString(raw, 'amount')), NULL)     AS amount,
    if(value_type = 'quantity', extract(JSONExtractString(raw, 'unit'), '[QPL][0-9]+$'), '') AS unit,
    if(value_type = 'quantity', toFloat64OrNull(JSONExtractString(raw, 'lowerBound')), NULL) AS lower_bound,
    if(value_type = 'quantity', toFloat64OrNull(JSONExtractString(raw, 'upperBound')), NULL) AS upper_bound,
    if(value_type = 'time', toUInt8(JSONExtractUInt(raw, 'precision')), 0)                   AS time_precision,
    if(value_type = 'time', extract(JSONExtractString(raw, 'calendarmodel'), '[QPL][0-9]+$'), '') AS calendar,
    if(value_type = 'globecoordinate', JSONExtract(raw, 'latitude', 'Nullable(Float64)'), NULL)   AS latitude,
    if(value_type = 'globecoordinate', JSONExtract(raw, 'longitude', 'Nullable(Float64)'), NULL)  AS longitude,
    if(value_type = 'globecoordinate', JSONExtract(raw, 'precision', 'Nullable(Float64)'), NULL)  AS coord_precision,
    if(value_type = 'globecoordinate', extract(JSONExtractString(raw, 'globe'), '[QPL][0-9]+$'), '') AS globe,
    if(value_type = 'monolingualtext', JSONExtractString(raw, 'language'), '')               AS language
    FROM (
        SELECT toUInt64OrZero(substring(id, 2)) AS page_id,
               arrayFlatten(arrayMap(p -> arrayMap(s -> (p, s), JSONExtractArrayRaw(statements, p)),
                                     JSONExtractKeys(statements))) AS sts
        FROM file('__FILE__', JSONEachRow, 'id String, statements String')
        SETTINGS input_format_json_read_objects_as_strings = 1
    ) ARRAY JOIN sts AS ps, arrayEnumerate(sts) AS n
)
