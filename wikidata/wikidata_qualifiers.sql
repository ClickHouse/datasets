-- What narrows each statement: "population 286 **as of 2020**", "spouse X **from 1961 until
-- 1982**", "office held **succeeded by** Y". One row per qualifier snak.
--
-- Qualifiers are why Wikidata can hold a changing world in a table of triples. Without them
-- "population of Nancy" has a dozen contradictory values; with P585 (point in time) on each it
-- is a time series. The ones to know: P585 point in time, P580/P582 start and end, P1545 series
-- ordinal, P459 determination method, P518 applies to part.
--
-- Joins to `wikidata_claims` on (entity, statement). The value columns mean exactly what they
-- mean there.
ATTACH TABLE datasets.wikidata_qualifiers UUID 'eccf6b95-c4bc-54ae-8cb3-72d2a7fb9335'
(
    entity String,
    statement UInt16 COMMENT 'Which statement of that entity this qualifies',
    property LowCardinality(String) COMMENT 'P585 point in time, P580 start time, P582 end time, ...',
    datatype LowCardinality(String) COMMENT 'What kind of value the property takes: wikibase-item, string, quantity, time, external-id, commonsMedia, ...',
    snaktype LowCardinality(String) COMMENT 'value, or somevalue ("there is one but we do not know it") or novalue ("there is none")',
    value_type LowCardinality(String) COMMENT 'wikibase-entityid, string, quantity, time, monolingualtext, globecoordinate',
    value String COMMENT 'The canonical text of the value whatever its type - the Q-id, the string, the amount, the time. This is the column to filter on',
    amount Nullable(Float64) COMMENT 'Quantities: the amount as a number',
    unit LowCardinality(String) COMMENT 'Quantities: the unit as a Q-id; empty means dimensionless',
    lower_bound Nullable(Float64) COMMENT 'Quantities: the stated uncertainty, where there is one',
    upper_bound Nullable(Float64),
    time_precision UInt8 COMMENT 'Times: 9 = year, 10 = month, 11 = day, 14 = second. 0 when this is not a time - a date with precision 9 is a year and its month and day are padding',
    calendar LowCardinality(String) COMMENT 'Times: Q1985727 Gregorian or Q1985786 Julian',
    latitude Nullable(Float64),
    longitude Nullable(Float64),
    coord_precision Nullable(Float64) COMMENT 'Coordinates: the stated precision in degrees',
    globe LowCardinality(String) COMMENT 'Coordinates: which body. Q2 is Earth; Wikidata also has Mars, the Moon and a few hundred others',
    language LowCardinality(String) COMMENT 'Monolingual text: which language the value is in'
)
ENGINE = MergeTree
ORDER BY (entity, statement, property)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
