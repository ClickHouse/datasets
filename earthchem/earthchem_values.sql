-- Every number in PetDB 2.0: one row per measured quantity of one analysis - an oxide, a trace
-- element, an isotope ratio, an age, a temperature, a modal abundance. About 7.3 million rows.
--
-- This is the long form. Wide rows (a column per element, as GEOROC publishes) would need some
-- four hundred mostly empty columns and would still have to choose between a sample's several
-- analyses of the same element; here the choice is the query's. To put one analysis's major
-- elements side by side, group by batch_id and take anyIf(value, variable = 'SiO2') and so on.
--
-- `value` is the measurement in `unit`, as published. `display_value`/`display_unit` are the
-- API's conversion to the unit PetDB displays for the quantity, and are what to compare across
-- papers: one paper reports Ti in ppm and the next TiO2 in wt%. `value_text` is the original text.
--
-- A few columns of the analysis (data_source, analysis_type, analyzed_material, mineral_name,
-- rock_class, the coordinates) are repeated here so that the common questions - all MgO in
-- whole-rock basalts, all Fo in olivine - need no join. Everything else is in
-- earthchem_analyses, on batch_id.
--
-- The same quantity can appear twice in one batch (about 4% of batches, measured 2026-11-29),
-- for instance one oxide reported by two methods in one table. `position` keeps them apart.
ATTACH TABLE datasets.earthchem_values UUID '16c12cb5-f640-57bc-b9bb-5927323bbb23'
(
    variable LowCardinality(String) COMMENT 'SiO2, MgO, La, Sr87_Sr86, Age, Fo, ...',
    variable_group LowCardinality(String) COMMENT 'MAJ major, TE trace, REE, IR isotope ratios, IS stable isotopes, AGE, VO volatiles, NGAS noble gases, US U-series, MODE, EM end members, MD model data, RT, SPEC',
    value Nullable(Float64) COMMENT 'the value in unit, as published',
    unit LowCardinality(String) COMMENT 'wt%, ppm, ppb, mol%, Ma, per mil, ...',
    display_value Nullable(Float64) COMMENT 'the value converted to display_unit',
    display_unit LowCardinality(String),
    value_text String COMMENT 'the value''s original text',
    stdev_value Nullable(Float64),
    stdev_type LowCardinality(String) COMMENT '1S, 2S, S, 1S-REL, ...',
    stdev_unit LowCardinality(String),
    method_code LowCardinality(String),
    method_name LowCardinality(String),
    laboratory LowCardinality(String),
    comment String,
    batch_id String COMMENT 'earthchem_analyses.batch_id',
    position UInt16 COMMENT 'order of the value within its analysis',
    sample_id String COMMENT 'earthchem_analyses.sample_id',
    sample_num UInt32,
    data_source LowCardinality(String),
    analysis_type LowCardinality(String),
    analyzed_material LowCardinality(String),
    mineral_name LowCardinality(String),
    rock_class LowCardinality(String),
    longitude Nullable(Float64),
    latitude Nullable(Float64)
)
ENGINE = MergeTree
ORDER BY (variable, analyzed_material, mineral_name, sample_num, batch_id, position)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
