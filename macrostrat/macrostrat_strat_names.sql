-- Macrostrat stratigraphic names: every named rock unit Macrostrat knows - bed, member, formation,
-- group, supergroup - with its place in the hierarchy (bed_id ... sgp_id), its concept and its age
-- range. From /api/v2/defs/strat_names?all.
--
-- The typed columns are DEFAULT expressions over doc, so they are filled from it at insert time
-- and the record itself stays whole. Macrostrat's JSON gives some numbers as strings ("34.85300")
-- and others as numbers; the expressions read both. Licence CC BY 4.0: cite Peters, S.E. et al.,
-- Macrostrat: a platform for geological data integration and deep-time research (macrostrat.org).
ATTACH TABLE datasets.macrostrat_strat_names UUID '18d44bf6-25e9-57f5-86dd-e0f688dd550c'
(
    strat_name_id UInt32 DEFAULT ifNull(toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'strat_name_id'))), 0),
    strat_name String DEFAULT JSONExtractString(doc, 'strat_name'),
    strat_name_long String DEFAULT JSONExtractString(doc, 'strat_name_long'),
    rank LowCardinality(String) DEFAULT JSONExtractString(doc, 'rank') COMMENT 'Bed, Mbr, Fm, SubGp, Gp, SGp',
    concept_id Nullable(UInt32) DEFAULT toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'concept_id'))) COMMENT 'macrostrat_strat_name_concepts',
    fm String DEFAULT JSONExtractString(doc, 'fm'),
    gp String DEFAULT JSONExtractString(doc, 'gp'),
    b_age Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'b_age'))) COMMENT 'Ma',
    t_age Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 't_age'))) COMMENT 'Ma',
    b_period LowCardinality(String) DEFAULT JSONExtractString(doc, 'b_period'),
    t_period LowCardinality(String) DEFAULT JSONExtractString(doc, 't_period'),
    t_units Nullable(UInt32) DEFAULT toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 't_units'))) COMMENT 'Units carrying the name',
    ref_id Nullable(UInt32) DEFAULT toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'ref_id'))),
    doc String CODEC(ZSTD(3)) COMMENT 'The record exactly as the API returned it, JSON. Every typed column above is derived from it; fields not broken out - nested lithology proportions, references, attributes - are here: JSONExtract(doc, ''lith'', ''Array(JSON)'')'
)
ENGINE = MergeTree
ORDER BY (strat_name_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
