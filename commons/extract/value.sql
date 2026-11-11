-- The value projection for Structured Data on Commons statements.
--
-- Byte for byte the same as wikidata/extract/value.sql, and deliberately so: Commons structured
-- data is a Wikibase, its statements have the same shape as Wikidata's, and a reader who has
-- learnt one of the two tables should not have to learn the other. The copy is here rather than
-- a reference because a dataset in this collection stands on its own.
--
-- A *snak* is Wikibase's name for one property-value assertion: `{snaktype, property, datavalue:
-- {value, type}, datatype}`.
--
-- The caller must have an alias named `snak` holding the snak JSON.
--
-- `value` is the one column to reach for: the canonical text of the value whatever its type - a
-- Q-id for an entity, the string for a string, the amount for a quantity, the time for a time.
-- `WHERE property = 'P31' AND value = 'Q5'` is "is a human" and needs nothing else.
--
-- `extract(u, '[QPL][0-9]+$')` turns Wikidata's URI form of an entity reference into the bare id:
-- units, calendar models and globes arrive as `http://www.wikidata.org/entity/Q712226`, and a
-- dimensionless quantity arrives as the string `1`, which the pattern correctly reduces to ''.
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
