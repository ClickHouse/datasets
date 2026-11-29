-- Macrostrat fossils: Paleobiology Database collections matched to Macrostrat units, with the
-- collection's age range, occurrence count and location. From /api/v2/fossils?project_id=<all>
-- &format=geojson. This is the matched subset (52,000 collections); the PBDB itself is not
-- mirrored here.
--
-- The typed columns are DEFAULT expressions over doc, so they are filled from it at insert time
-- and the record itself stays whole. Macrostrat's JSON gives some numbers as strings ("34.85300")
-- and others as numbers; the expressions read both. Licence CC BY 4.0: cite Peters, S.E. et al.,
-- Macrostrat: a platform for geological data integration and deep-time research (macrostrat.org).
ATTACH TABLE datasets.macrostrat_fossils UUID '1b1ee5dd-3fff-5fda-85c1-5c919ff595f3'
(
    cltn_id UInt32 DEFAULT ifNull(toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'cltn_id'))), 0) COMMENT 'PBDB collection number',
    cltn_name String DEFAULT JSONExtractString(doc, 'cltn_name'),
    t_age Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 't_age'))) COMMENT 'Ma',
    b_age Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'b_age'))) COMMENT 'Ma',
    pbdb_occs Nullable(UInt32) DEFAULT toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'pbdb_occs'))) COMMENT 'Taxon occurrences in the collection',
    unit_id Nullable(UInt32) DEFAULT toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'unit_id'))),
    col_id UInt32 DEFAULT ifNull(toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'col_id'))), 0),
    strat_name_concept_id Nullable(UInt32) DEFAULT toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'strat_name_concept_id'))),
    lng Nullable(Float64) COMMENT 'From the GeoJSON point',
    lat Nullable(Float64),
    doc String CODEC(ZSTD(3)) COMMENT 'The record exactly as the API returned it, JSON. Every typed column above is derived from it; fields not broken out - nested lithology proportions, references, attributes - are here: JSONExtract(doc, ''lith'', ''Array(JSON)'')'
)
ENGINE = MergeTree
ORDER BY (col_id, cltn_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
