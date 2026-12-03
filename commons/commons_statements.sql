-- Structured Data on Commons: 1.58 billion statements saying, in Wikidata's vocabulary, what
-- each file is and who may use it.
--
-- Commons runs a Wikibase of its own alongside the wiki. Every file has a *mediainfo* entity
-- whose id is `M` plus the page id - `M238` is page 238 - so `page_id` here joins straight to
-- `commons_files` and `commons_pages`, and `value` holds Wikidata Q-ids that join to
-- `datasets.wikidata_entities`.
--
-- **Most of it is machine-written and restates the file itself.** The commonest properties are
-- P1163 MIME type, P3575 data size, P4092 checksum, P2048/P2049 height and width - all of which
-- are already columns of `commons_files`, written into the Wikibase by a bot. The properties
-- that say something new are the ones worth knowing:
--
--   P180  depicts            what is in the picture, as a Wikidata item
--   P275  copyright license  the license as a Q-id rather than as a template name
--   P6216 copyright status   copyrighted, public domain, ...
--   P170  creator            who made the work, as an item where one exists
--   P195  collection         the museum or archive it comes from
--   P571  inception          when the work was made, which is not when the file was uploaded
--
-- `P180` is the interesting one and the sparsest: fewer than a tenth of files have ever been
-- told what they show.
--
-- The twelve value columns are the same twelve as `datasets.wikidata_claims`, on purpose.
-- Qualifiers and references are not loaded - Commons structured data carries few of either.
ATTACH TABLE datasets.commons_statements UUID 'a52bad4b-4046-5f6f-b079-6d3ad5041ae3'
(
    property LowCardinality(String) COMMENT 'P180 depicts, P275 license, P6216 copyright status - join to datasets.wikidata_entities.id for the name',
    page_id UInt64 COMMENT 'The Commons page; the mediainfo entity was M<page_id>',
    statement UInt16 COMMENT 'Index of the statement within the entity, in dump order',
    rank LowCardinality(String) COMMENT 'preferred, normal or deprecated',
    datatype LowCardinality(String) COMMENT 'What kind of value the property takes: wikibase-item, string, quantity, time, commonsMedia, ...',
    snaktype LowCardinality(String) COMMENT 'value, or somevalue ("there is one but we do not know it") or novalue',
    value_type LowCardinality(String) COMMENT 'wikibase-entityid, string, quantity, time, monolingualtext, globecoordinate',
    value String COMMENT 'The canonical text of the value whatever its type - the Q-id, the string, the amount, the time. This is the column to filter on',
    amount Nullable(Float64),
    unit LowCardinality(String) COMMENT 'Quantities: the unit as a Wikidata Q-id; empty means dimensionless',
    lower_bound Nullable(Float64),
    upper_bound Nullable(Float64),
    time_precision UInt8 COMMENT 'Times: 9 = year, 10 = month, 11 = day. 0 when this is not a time',
    calendar LowCardinality(String),
    latitude Nullable(Float64),
    longitude Nullable(Float64),
    coord_precision Nullable(Float64),
    globe LowCardinality(String) COMMENT 'Coordinates: which body, as a Q-id. Q2 is Earth',
    language LowCardinality(String) COMMENT 'Monolingual text: which language the value is in',
    INDEX page_lookup page_id TYPE minmax GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY (property, page_id, statement)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
