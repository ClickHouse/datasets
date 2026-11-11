-- Where each statement says it came from: around two billion rows, a third of this dataset, and
-- the thing that separates Wikidata from a pile of assertions.
--
-- A statement can carry several reference blocks - several independent sources - and `block`
-- numbers them from 1. The snaks within a block are the fields of that one citation: P248
-- stated in, P854 reference URL, P813 retrieved, P1476 title, P577 publication date. A block is
-- one source; reading the rows of a block together is reading one footnote.
--
-- Most of it is machine provenance. P143 "imported from Wikimedia project" with a value of
-- `Q328` (English Wikipedia) means a bot copied the claim out of an infobox, which is weaker
-- evidence than it looks: the Wikipedia article may itself have taken it from Wikidata. A
-- reference whose block contains P248 or P854 was cited to something outside the movement.
--
-- Joins to `wikidata_claims` on (entity, statement).
ATTACH TABLE datasets.wikidata_references UUID '2e84eca8-f590-5689-9d76-01321006595c'
(
    entity String,
    statement UInt16,
    block UInt8 COMMENT 'Which reference block of that statement, from 1. One block is one source',
    property LowCardinality(String) COMMENT 'P248 stated in, P854 reference URL, P813 retrieved, P143 imported from',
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
ORDER BY (entity, statement, block, property)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
