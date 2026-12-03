-- Macrostrat measurements: geochemical, geochronological and geophysical measurements on samples -
-- U-Pb ages, isotope ratios, major and trace elements, TOC, porosity, ... - one row per sample and
-- measurement type, the values as arrays (several analyses of one sample). Matched to units and
-- columns where Macrostrat could. From /api/v2/measurements?measurement_id=<each>&response=long
-- &show_values, one request per measurement type in /defs/measurements.
--
-- The typed columns are DEFAULT expressions over doc, so they are filled from it at insert time
-- and the record itself stays whole. Macrostrat's JSON gives some numbers as strings ("34.85300")
-- and others as numbers; the expressions read both. License CC BY 4.0: cite Peters, S.E. et al.,
-- Macrostrat: a platform for geological data integration and deep-time research (macrostrat.org).
ATTACH TABLE datasets.macrostrat_measurements UUID '63ebe1ae-b8e7-5a29-9946-c30c2c54e52d'
(
    measurement_id UInt32 DEFAULT ifNull(toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'measurement_id'))), 0) COMMENT 'The measurement type; macrostrat_definitions WHERE kind = measurements',
    measuremeta_id UInt32 DEFAULT ifNull(toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'measuremeta_id'))), 0) COMMENT 'The sample',
    measurement LowCardinality(String) DEFAULT JSONExtractString(doc, 'measurement'),
    measure_units LowCardinality(String) DEFAULT JSONExtractString(doc, 'measure_units'),
    measure_phase LowCardinality(String) DEFAULT JSONExtractString(doc, 'measure_phase') COMMENT 'What was measured: zircon, whole rock, ...',
    method LowCardinality(String) DEFAULT JSONExtractString(doc, 'method'),
    n Nullable(UInt32) DEFAULT toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'n'))) COMMENT 'Analyses',
    measure_value Array(Nullable(Float64)) DEFAULT JSONExtract(doc, 'measure_value', 'Array(Nullable(Float64))'),
    measure_error Array(Nullable(Float64)) DEFAULT JSONExtract(doc, 'measure_error', 'Array(Nullable(Float64))'),
    error_units LowCardinality(String) DEFAULT JSONExtractString(doc, 'error_units'),
    sample_name String DEFAULT JSONExtractString(doc, 'sample_name'),
    geo_unit String DEFAULT JSONExtractString(doc, 'geo_unit') COMMENT 'The unit as the samples source named it',
    samp_lith LowCardinality(String) DEFAULT JSONExtractString(doc, 'samp_lith'),
    lat Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'lat'))),
    lng Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'lng'))),
    unit_id Nullable(UInt32) DEFAULT toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'unit_id'))),
    col_id Nullable(UInt32) DEFAULT toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'col_id'))),
    strat_name_id Nullable(UInt32) DEFAULT toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'strat_name_id'))),
    ref_id Nullable(UInt32) DEFAULT toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'ref_id'))),
    ref String DEFAULT JSONExtractString(doc, 'ref'),
    doc String CODEC(ZSTD(3)) COMMENT 'The record exactly as the API returned it, JSON. Every typed column above is derived from it; fields not broken out - nested lithology proportions, references, attributes - are here: JSONExtract(doc, ''lith'', ''Array(JSON)'')'
)
ENGINE = MergeTree
ORDER BY (measurement_id, measuremeta_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
