-- Macrostrat geologic map polygons: Macrostrat's harmonised compilation of geologic maps - nearly
-- nine hundred published maps (USGS, state and national surveys, global compilations), at four
-- scales, each polygon a mapped rock unit with its name, lithology, description, age interval and
-- the Macrostrat units and stratigraphic names it was matched to. The surface the geologic map at
-- macrostrat.org draws, as rows.
--
-- Harvested from /api/v2/geologic_units/map?map_id=<1,000 ids>&format=geojson_bare, walking the
-- whole map_id space - there is no bulk export (see macrostrat/harvest_polygons.py). Map lines
-- (faults, contacts, folds) have no API route and are not here.
--
-- Scales overlap by design: the same ground is usually covered by a tiny, a small, a medium and a
-- large scale map, so a point query returns one polygon per scale that covers it, and an area sum
-- over everything counts the land several times. Filter on scale, or pick the largest scale that
-- covers a point, as macrostrat.org does.
--
-- Each source map keeps its own terms; Macrostrat redistributes them under CC BY 4.0. Cite
-- Macrostrat and the source map (macrostrat_map_sources, by source_id).
ATTACH TABLE datasets.macrostrat_map_polygons UUID 'be83d322-a460-5e96-822e-cad1cce337ad'
(
    map_id UInt32 COMMENT 'Macrostrat''s polygon id',
    source_id UInt32 COMMENT 'The source map: macrostrat_map_sources',
    scale LowCardinality(String) COMMENT 'tiny, small, medium or large - the scale of the source map',
    name String COMMENT 'The map unit''s name as the source map gives it, often with its label: ''Wonewoc Formation (Cw)''',
    strat_name String COMMENT 'Stratigraphic name, formal or informal',
    lith String COMMENT 'Lithology as text from the source map; liths has Macrostrat''s matched lithology ids',
    descrip String COMMENT 'The source map''s unit description',
    comments String,
    macro_units Array(UInt32) COMMENT 'macrostrat_units matched to the polygon',
    strat_names Array(UInt32) COMMENT 'macrostrat_strat_names matched to the polygon',
    liths Array(UInt32) COMMENT 'Lithology ids: macrostrat_definitions WHERE kind = ''lithologies''',
    t_int_id Nullable(UInt32) COMMENT 'Interval containing the top (youngest) boundary: macrostrat_intervals',
    t_int_age Nullable(Float64) COMMENT 'Ma',
    t_int_name LowCardinality(String),
    b_int_id Nullable(UInt32) COMMENT 'Interval containing the bottom (oldest) boundary',
    b_int_age Nullable(Float64) COMMENT 'Ma',
    b_int_name LowCardinality(String),
    t_age Nullable(Float64) COMMENT 'Best estimate of the top age, Ma, using the matched units where there are any',
    b_age Nullable(Float64) COMMENT 'Best estimate of the bottom age, Ma',
    best_int_name LowCardinality(String),
    color LowCardinality(String) COMMENT 'Macrostrat''s map colour for the unit',
    geometry_type LowCardinality(String) COMMENT 'Polygon or MultiPolygon as the API gave it; geom is always a MultiPolygon',
    geom MultiPolygon COMMENT 'The polygon, WGS 84 degrees, as the API serves it'
)
ENGINE = MergeTree
ORDER BY (source_id, map_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
