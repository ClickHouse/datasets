-- Macrostrat units: every rock unit in every column - a body of rock with an age range, a thickness,
-- lithologies, environments and economic attributes, placed in its column's stack - for every
-- project and every status, 133,418 on 2026-11-29 (the PostgREST count of the units table is the same
-- number). From /api/v2/units?project_id=<all>&status_code=active,in process,obsolete&response=long.
-- A unit's status is its column's: join macrostrat_columns on col_id for status_code.
--
-- The typed columns are DEFAULT expressions over doc, so they are filled from it at insert time
-- and the record itself stays whole. Macrostrat's JSON gives some numbers as strings ("34.85300")
-- and others as numbers; the expressions read both. License CC BY 4.0: cite Peters, S.E. et al.,
-- Macrostrat: a platform for geological data integration and deep-time research (macrostrat.org).
ATTACH TABLE datasets.macrostrat_units UUID 'becc53d7-4726-5baf-aa22-3d623e4a41d6'
(
    unit_id UInt32 DEFAULT ifNull(toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'unit_id'))), 0),
    section_id UInt32 DEFAULT ifNull(toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'section_id'))), 0),
    col_id UInt32 DEFAULT ifNull(toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'col_id'))), 0),
    project_id UInt16 DEFAULT ifNull(toUInt16OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'project_id'))), 0),
    unit_name String DEFAULT JSONExtractString(doc, 'unit_name'),
    strat_name_id Nullable(UInt32) DEFAULT toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'strat_name_id'))) COMMENT 'macrostrat_strat_names',
    strat_name_long String DEFAULT JSONExtractString(doc, 'strat_name_long'),
    mbr String DEFAULT JSONExtractString(doc, 'Mbr') COMMENT 'Member',
    fm String DEFAULT JSONExtractString(doc, 'Fm') COMMENT 'Formation',
    gp String DEFAULT JSONExtractString(doc, 'Gp') COMMENT 'Group',
    sgp String DEFAULT JSONExtractString(doc, 'SGp') COMMENT 'Supergroup',
    t_age Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 't_age'))) COMMENT 'Top (youngest) age, Ma',
    b_age Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'b_age'))) COMMENT 'Bottom (oldest) age, Ma',
    t_int_name LowCardinality(String) DEFAULT JSONExtractString(doc, 't_int_name'),
    b_int_name LowCardinality(String) DEFAULT JSONExtractString(doc, 'b_int_name'),
    max_thick Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'max_thick'))) COMMENT 'Metres',
    min_thick Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'min_thick'))) COMMENT 'Metres',
    outcrop LowCardinality(String) DEFAULT JSONExtractString(doc, 'outcrop') COMMENT 'surface, subsurface or both',
    color LowCardinality(String) DEFAULT JSONExtractString(doc, 'color'),
    pbdb_collections Nullable(UInt32) DEFAULT toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'pbdb_collections'))),
    liths Array(String) DEFAULT arrayMap(x -> JSONExtractString(x, 'name'), JSONExtractArrayRaw(doc, 'lith')) COMMENT 'Lithology names; proportions and attributes are in doc',
    environs Array(String) DEFAULT arrayMap(x -> JSONExtractString(x, 'name'), JSONExtractArrayRaw(doc, 'environ')) COMMENT 'Depositional environment names',
    econs Array(String) DEFAULT arrayMap(x -> JSONExtractString(x, 'name'), JSONExtractArrayRaw(doc, 'econ')) COMMENT 'Economic attributes (coal, oil reservoir, ore, ...)',
    clat Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'clat'))) COMMENT 'The columns centroid',
    clng Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'clng'))),
    t_plat Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 't_plat'))) COMMENT 'Palaeolatitude of the column at the units top age',
    t_plng Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 't_plng'))),
    b_plat Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'b_plat'))) COMMENT 'Palaeolatitude at the bottom age',
    b_plng Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'b_plng'))),
    doc String CODEC(ZSTD(3)) COMMENT 'The record exactly as the API returned it, JSON. Every typed column above is derived from it; fields not broken out - nested lithology proportions, references, attributes - are here: JSONExtract(doc, ''lith'', ''Array(JSON)'')'
)
ENGINE = MergeTree
ORDER BY (col_id, unit_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
