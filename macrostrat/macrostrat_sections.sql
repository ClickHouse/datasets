-- Macrostrat sections: the gap-bound packages of units within each column (a section is a run of
-- units with no unconformity inside it). From /api/v2/sections?project_id=<all>&status_code=<all>.
-- A handful of section_ids appear twice in the API's answer (8 of 11,884 measured); they are kept.
--
-- The typed columns are DEFAULT expressions over doc, so they are filled from it at insert time
-- and the record itself stays whole. Macrostrat's JSON gives some numbers as strings ("34.85300")
-- and others as numbers; the expressions read both. License CC BY 4.0: cite Peters, S.E. et al.,
-- Macrostrat: a platform for geological data integration and deep-time research (macrostrat.org).
ATTACH TABLE datasets.macrostrat_sections UUID '3976a12e-0df3-5d72-99af-cbc717a9cfa3'
(
    section_id UInt32 DEFAULT ifNull(toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'section_id'))), 0),
    col_id UInt32 DEFAULT ifNull(toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'col_id'))), 0),
    project_id UInt16 DEFAULT ifNull(toUInt16OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'project_id'))), 0),
    t_age Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 't_age'))) COMMENT 'Ma',
    b_age Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'b_age'))) COMMENT 'Ma',
    max_thick Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'max_thick'))) COMMENT 'Metres',
    min_thick Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'min_thick'))) COMMENT 'Metres',
    pbdb_collections Nullable(UInt32) DEFAULT toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'pbdb_collections'))),
    doc String CODEC(ZSTD(3)) COMMENT 'The record exactly as the API returned it, JSON. Every typed column above is derived from it; fields not broken out - nested lithology proportions, references, attributes - are here: JSONExtract(doc, ''lith'', ''Array(JSON)'')'
)
ENGINE = MergeTree
ORDER BY (col_id, section_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
