-- Every number in the GEOROC precompiled files: one row per non-empty quantity cell - an oxide, a
-- trace element, an isotope ratio, a noble-gas abundance - of one row of georoc_samples.
--
-- `item` is the column header exactly as GEOROC writes it (SIO2(WT%), LA(PPM), SR87_SR86,
-- HE3_HE4(R/R(A))); `quantity` and `unit` are that header split at its last bracket (SIO2 and WT%;
-- an isotope ratio has no unit). `value` is the number, NULL where the cell is not one, in which
-- case `value_text` still has what the cell said. `citations` are the references the cell itself
-- names, when it names some; otherwise the row's citations in georoc_samples apply.
--
-- A few columns of the sample row are repeated so that the usual questions - all La in volcanic
-- whole rocks of convergent margins - need no join. Everything else is in georoc_samples on
-- (file, row).
ATTACH TABLE datasets.georoc_values UUID '29d9d51c-89ac-5e29-8f54-d931ada73359'
(
    quantity LowCardinality(String) COMMENT 'SIO2, LA, SR87_SR86, ...',
    unit LowCardinality(String) COMMENT 'WT%, PPM, PPB, AT/G, CCMSTP/G, ...; empty for a ratio',
    value Nullable(Float64),
    value_text String COMMENT 'the cell as published, without its reference markers',
    item LowCardinality(String) COMMENT 'the column header, verbatim',
    citations Array(UInt32) COMMENT 'references named in the cell itself',
    compilation LowCardinality(String),
    file LowCardinality(String),
    row UInt32 COMMENT 'georoc_samples.row',
    unique_id String COMMENT 'georoc_samples.unique_id',
    sample_name String,
    material LowCardinality(String),
    mineral LowCardinality(String),
    rock_type LowCardinality(String),
    rock_name LowCardinality(String),
    tectonic_setting LowCardinality(String),
    latitude Nullable(Float64),
    longitude Nullable(Float64)
)
ENGINE = MergeTree
ORDER BY (quantity, material, rock_type, compilation, file, row)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
