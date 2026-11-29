-- Macrostrat stratigraphic name concepts: the definitions behind the names - largely the USGS
-- Geolex lexicon - with the geologic age as written, the province, usage notes and a link to the
-- lexicon entry. From /api/v2/defs/strat_name_concepts?all.
--
-- The typed columns are DEFAULT expressions over doc, so they are filled from it at insert time
-- and the record itself stays whole. Macrostrat's JSON gives some numbers as strings ("34.85300")
-- and others as numbers; the expressions read both. Licence CC BY 4.0: cite Peters, S.E. et al.,
-- Macrostrat: a platform for geological data integration and deep-time research (macrostrat.org).
ATTACH TABLE datasets.macrostrat_strat_name_concepts UUID '48544afc-3fb5-5b7e-ac71-2c1b3a14da96'
(
    concept_id UInt32 DEFAULT ifNull(toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'concept_id'))), 0),
    name String DEFAULT JSONExtractString(doc, 'name'),
    geologic_age String DEFAULT JSONExtractString(doc, 'geologic_age') COMMENT 'As written in the lexicon',
    b_int_id Nullable(UInt32) DEFAULT toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'b_int_id'))),
    t_int_id Nullable(UInt32) DEFAULT toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 't_int_id'))),
    province LowCardinality(String) DEFAULT JSONExtractString(doc, 'province'),
    usage_notes String DEFAULT JSONExtractString(doc, 'usage_notes'),
    other String DEFAULT JSONExtractString(doc, 'other'),
    url String DEFAULT JSONExtractString(doc, 'url'),
    author LowCardinality(String) DEFAULT JSONExtractString(doc, 'author'),
    doc String CODEC(ZSTD(3)) COMMENT 'The record exactly as the API returned it, JSON. Every typed column above is derived from it; fields not broken out - nested lithology proportions, references, attributes - are here: JSONExtract(doc, ''lith'', ''Array(JSON)'')'
)
ENGINE = MergeTree
ORDER BY (concept_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
