-- Macrostrat minerals: mineral names with formula, crystal system, hardness, colour and lustre, and a
-- link to the mindat.org entry they came from. From /api/v2/defs/minerals?all.
--
-- The typed columns are DEFAULT expressions over doc, so they are filled from it at insert time
-- and the record itself stays whole. Macrostrat's JSON gives some numbers as strings ("34.85300")
-- and others as numbers; the expressions read both. License CC BY 4.0: cite Peters, S.E. et al.,
-- Macrostrat: a platform for geological data integration and deep-time research (macrostrat.org).
ATTACH TABLE datasets.macrostrat_minerals UUID '7ceec49e-4529-5c10-8127-5050064886ea'
(
    mineral_id UInt32 DEFAULT ifNull(toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'mineral_id'))), 0),
    mineral String DEFAULT JSONExtractString(doc, 'mineral'),
    mineral_type LowCardinality(String) DEFAULT JSONExtractString(doc, 'mineral_type'),
    formula String DEFAULT JSONExtractString(doc, 'formula'),
    crystal_form LowCardinality(String) DEFAULT JSONExtractString(doc, 'crystal_form'),
    hardness_min Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'hardness_min'))) COMMENT 'Mohs',
    hardness_max Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'hardness_max'))) COMMENT 'Mohs',
    mineral_color String DEFAULT JSONExtractString(doc, 'mineral_color'),
    lustre String DEFAULT JSONExtractString(doc, 'lustre'),
    url String DEFAULT JSONExtractString(doc, 'url'),
    doc String CODEC(ZSTD(3)) COMMENT 'The record exactly as the API returned it, JSON. Every typed column above is derived from it; fields not broken out - nested lithology proportions, references, attributes - are here: JSONExtract(doc, ''lith'', ''Array(JSON)'')'
)
ENGINE = MergeTree
ORDER BY (mineral_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
