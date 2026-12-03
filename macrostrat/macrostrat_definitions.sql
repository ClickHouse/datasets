-- Macrostrat's small dictionaries, one table: lithologies, lithology_attributes, environments,
-- econs, structures, grainsizes, measurements (the measurement types), plates, timescales, projects
-- and groups (column groups), each from /api/v2/defs/<kind>?all. kind says which; id is the
-- dictionary's own id (lith_id, environ_id, measure_id, ...); the full record is in doc.
--
-- The typed columns are DEFAULT expressions over doc, so they are filled from it at insert time
-- and the record itself stays whole. Macrostrat's JSON gives some numbers as strings ("34.85300")
-- and others as numbers; the expressions read both. License CC BY 4.0: cite Peters, S.E. et al.,
-- Macrostrat: a platform for geological data integration and deep-time research (macrostrat.org).
ATTACH TABLE datasets.macrostrat_definitions UUID '7e9e87eb-691f-5861-967c-4ba786dbde71'
(
    kind LowCardinality(String) COMMENT 'Which dictionary',
    id UInt32 COMMENT 'The dictionarys own id field',
    name String COMMENT 'name, or timescale/project/grain_name/col_group where the dictionary calls it that',
    type LowCardinality(String) DEFAULT JSONExtractString(doc, 'type'),
    class LowCardinality(String) DEFAULT JSONExtractString(doc, 'class'),
    color LowCardinality(String) DEFAULT JSONExtractString(doc, 'color'),
    t_units Nullable(UInt32) DEFAULT toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 't_units'))) COMMENT 'Units using it, where the dictionary counts',
    doc String CODEC(ZSTD(3)) COMMENT 'The record exactly as the API returned it, JSON. Every typed column above is derived from it; fields not broken out - nested lithology proportions, references, attributes - are here: JSONExtract(doc, ''lith'', ''Array(JSON)'')'
)
ENGINE = MergeTree
ORDER BY (kind, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
