-- Every statement Wikidata holds: about 1.5 billion rows, and the substance of the project.
--
-- A statement is (entity, property, value) with a rank and, usually, a source. `Q42 P31 Q5` is
-- "Douglas Adams is a human". The property vocabulary is itself in `wikidata_entities` - join
-- `property` to `id` where `type = 'property'` to find out that P31 is "instance of".
--
-- **`value` is the column to filter on.** It carries the canonical text of the value whatever
-- the type is: the Q-id for an entity, the string for a string, the amount for a quantity, the
-- ISO timestamp for a time. `WHERE property = 'P31' AND value = 'Q5'` is every human, and needs
-- none of the typed columns. Those are there for arithmetic: `amount` and `unit` for
-- quantities, `latitude`/`longitude` for coordinates, `time_precision` for how much of a date
-- is real.
--
-- **`rank` is not a quality score.** `preferred` marks the value to use when several compete -
-- the current population rather than the one from 1990 - `normal` is everything else, and
-- `deprecated` marks a value that is known to be wrong and is kept so that a source citing it
-- can be contradicted. A query that wants "the" value of a property should take `preferred` if
-- any exist and `normal` otherwise; one that takes `max()` over everything will include values
-- Wikidata has explicitly disowned.
--
-- `snaktype` distinguishes three things that are not the same: a value, `somevalue` ("this has
-- a father, nobody knows who"), and `novalue` ("this has no children, and that is a claim, not
-- a gap"). Only `value` rows have anything in `value`.
--
-- (entity, statement) identifies the row and is what `wikidata_qualifiers` and
-- `wikidata_references` point back at. `statement` is the index of the statement within its
-- entity in dump order; it is not Wikidata's statement GUID, which is not kept - see the README.
--
-- Sorted by property first, because the questions this table is for are about properties:
-- every human, every coordinate, every date of birth. Looking one entity up is helped by the
-- minmax index on `entity`, which works because within a property the rows are in entity order.
ATTACH TABLE datasets.wikidata_claims UUID 'ce5688bd-752a-5b0d-9107-9e346cfc2636'
(
    property LowCardinality(String) COMMENT 'P31, P625, P569 - join to wikidata_entities.id to find out what it means',
    entity String,
    statement UInt16 COMMENT 'Index of this statement within the entity; (entity, statement) joins to the qualifier and reference tables',
    rank LowCardinality(String) COMMENT 'preferred, normal or deprecated - see the note above, deprecated means known wrong',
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
    language LowCardinality(String) COMMENT 'Monolingual text: which language the value is in',
    qualifier_count UInt16 COMMENT 'Rows this statement has in wikidata_qualifiers',
    reference_count UInt16 COMMENT 'Reference blocks it has in wikidata_references',
    INDEX entity_lookup entity TYPE minmax GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY (property, entity, statement)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
