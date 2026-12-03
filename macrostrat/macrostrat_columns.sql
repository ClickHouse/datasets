-- Macrostrat columns: the stratigraphic columns Macrostrat is built from - a column is a region
-- (a polygon, typically a few thousand km2) with one ordered stack of rock units summarising its
-- geology through time. Every column of every project (North America, eODP ocean drilling, New
-- Zealand, Caribbean, South America, ...) and every status (active, in process, obsolete), with its
-- polygon and the summaries the API computes: units, sections, thickness, age range and lithology
-- mix. From /api/v2/columns?project_id=<all>&status_code=active,in process,obsolete&format=geojson
-- &response=long.
--
-- The typed columns are DEFAULT expressions over doc, so they are filled from it at insert time
-- and the record itself stays whole. Macrostrat's JSON gives some numbers as strings ("34.85300")
-- and others as numbers; the expressions read both. License CC BY 4.0: cite Peters, S.E. et al.,
-- Macrostrat: a platform for geological data integration and deep-time research (macrostrat.org).
ATTACH TABLE datasets.macrostrat_columns UUID 'f5228a94-3bfa-5938-8073-45596abeff19'
(
    col_id UInt32 DEFAULT ifNull(toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'col_id'))), 0) COMMENT 'Macrostrat column id; msha-style join key to units, sections, fossils, measurements',
    col_name String DEFAULT JSONExtractString(doc, 'col_name'),
    col_group LowCardinality(String) DEFAULT JSONExtractString(doc, 'col_group'),
    col_group_id Nullable(UInt32) DEFAULT toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'col_group_id'))),
    project_id UInt16 DEFAULT ifNull(toUInt16OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'project_id'))), 0) COMMENT 'See macrostrat_definitions WHERE kind = projects',
    project_name LowCardinality(String) DEFAULT JSONExtractString(doc, 'project_name'),
    col_type LowCardinality(String) DEFAULT JSONExtractString(doc, 'col_type') COMMENT 'column or section',
    status_code LowCardinality(String) DEFAULT JSONExtractString(doc, 'status_code') COMMENT 'active, in process or obsolete',
    lat Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'lat'))) COMMENT 'The columns reference point',
    lng Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'lng'))),
    col_area Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'col_area'))) COMMENT 'km2',
    t_units Nullable(UInt32) DEFAULT toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 't_units'))) COMMENT 'Units in the column',
    t_sections Nullable(UInt32) DEFAULT toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 't_sections'))) COMMENT 'Gap-bound packages in the column',
    max_thick Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'max_thick'))) COMMENT 'Metres',
    b_age Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'b_age'))) COMMENT 'Oldest age in the column, Ma',
    t_age Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 't_age'))) COMMENT 'Youngest age, Ma',
    b_int_name LowCardinality(String) DEFAULT JSONExtractString(doc, 'b_int_name'),
    t_int_name LowCardinality(String) DEFAULT JSONExtractString(doc, 't_int_name'),
    pbdb_collections Nullable(UInt32) DEFAULT toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'pbdb_collections'))) COMMENT 'Paleobiology Database collections matched to the columns units',
    liths Array(String) DEFAULT arrayMap(x -> JSONExtractString(x, 'name'), JSONExtractArrayRaw(doc, 'lith')) COMMENT 'Lithology names present; proportions are in doc',
    geometry_type LowCardinality(String) COMMENT 'Polygon or MultiPolygon as the API gave it; geom is always a MultiPolygon',
    geom MultiPolygon COMMENT 'The columns outline, WGS 84 degrees. Empty where the column has no polygon',
    doc String CODEC(ZSTD(3)) COMMENT 'The record exactly as the API returned it, JSON. Every typed column above is derived from it; fields not broken out - nested lithology proportions, references, attributes - are here: JSONExtract(doc, ''lith'', ''Array(JSON)'')'
)
ENGINE = MergeTree
ORDER BY (col_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
