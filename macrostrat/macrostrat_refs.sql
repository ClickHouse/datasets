-- Macrostrat references: the publications the column and unit data were compiled from. From
-- /api/v2/defs/refs?all.
--
-- The typed columns are DEFAULT expressions over doc, so they are filled from it at insert time
-- and the record itself stays whole. Macrostrat's JSON gives some numbers as strings ("34.85300")
-- and others as numbers; the expressions read both. License CC BY 4.0: cite Peters, S.E. et al.,
-- Macrostrat: a platform for geological data integration and deep-time research (macrostrat.org).
ATTACH TABLE datasets.macrostrat_refs UUID 'ad0a6618-db92-5646-94de-91ab5b97118a'
(
    ref_id UInt32 DEFAULT ifNull(toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'ref_id'))), 0),
    pub_year Nullable(UInt16) DEFAULT toUInt16OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'pub_year'))),
    author String DEFAULT JSONExtractString(doc, 'author'),
    ref String DEFAULT JSONExtractString(doc, 'ref') COMMENT 'The citation',
    doi String DEFAULT JSONExtractString(doc, 'doi'),
    url String DEFAULT JSONExtractString(doc, 'url'),
    t_units Nullable(UInt32) DEFAULT toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 't_units'))) COMMENT 'Units citing it',
    doc String CODEC(ZSTD(3)) COMMENT 'The record exactly as the API returned it, JSON. Every typed column above is derived from it; fields not broken out - nested lithology proportions, references, attributes - are here: JSONExtract(doc, ''lith'', ''Array(JSON)'')'
)
ENGINE = MergeTree
ORDER BY (ref_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
