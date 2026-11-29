-- Every analysis in PetDB 2.0, the EarthChem synthesis of igneous and metamorphic rock
-- geochemistry: one row per "batch" - one analysis of one material of one sample, by one method,
-- as one paper reported it - with the sample, the dataset and the citation inline.
--
-- PetDB began in 1996 at Lamont as the petrological database of the ocean floor (mid-ocean
-- ridge basalts, abyssal peridotites, back-arc and seamount lavas) and has grown to take in
-- continental and arc rocks, xenoliths, mineral and melt-inclusion analyses and geochronology.
-- Read from https://api.earthchem.org/v5/search/results, the API behind
-- https://earthchem.org/petdb; see the README for why that and not the old EarthChem Portal.
--
-- A batch is not a sample: one sample usually has several - a whole-rock major-element analysis
-- by XRF, a trace-element one by ICP-MS, a Sr-Nd isotope one, and a dozen microprobe spots on
-- its olivines. The values themselves are in earthchem_values, one row per number, joined on
-- batch_id; `variables` here lists which ones the batch reported.
--
-- `data_source` is PetDB for 96% of rows. The rest is EarthD (radiometric ages, tephra) and a
-- small remainder from other compilations the API serves through the same index.
--
-- `raw` is the record exactly as the API returned it, minus its values, so a field the API adds
-- later is not lost before a column is made for it.
--
-- Reloaded whole once a month (see update/run.sh); earthchem_loads says when.
ATTACH TABLE datasets.earthchem_analyses UUID '1ebff1cc-8649-5aed-9f00-7a8fa476463e'
(
    batch_id String COMMENT 'PetDB''s id of the analysis, 32 hex characters',
    data_source LowCardinality(String) COMMENT 'PetDB, EarthD, ...',
    analysis_type LowCardinality(String) COMMENT 'Rock Analysis, Mineral Analysis, Inclusion Analysis, Other Analysis',
    analyzed_material LowCardinality(String) COMMENT 'WHOLE ROCK, GLASS, MINERAL, INCLUSION, GROUNDMASS, ...',
    mineral_name LowCardinality(String) COMMENT 'for a mineral analysis: OLIVINE, CLINOPYROXENE, ...; empty otherwise',
    method_code LowCardinality(String) COMMENT 'XRF, EMP, ICPMS, LA-ICPMS, TIMS, ...',
    method_name LowCardinality(String),
    laboratory LowCardinality(String),
    analysis_description String COMMENT 'how the paper describes the analysis (normalisation, corrections, ...)',
    analysis_comment String,
    -- Whether the batch is an average of several analyses: Y, N, A, or empty.
    calc_avg LowCardinality(String),
    number_of_replicates String,
    spot_id String COMMENT 'the spot or grain label of a microanalysis, as published',
    grain LowCardinality(String) COMMENT 'PC phenocryst, GM groundmass, XC xenocryst, ...',
    mineral_size String,
    inclusion_type LowCardinality(String),
    inclusion_mineral LowCardinality(String),
    inclusion_size String,
    host_mineral LowCardinality(String),
    heated LowCardinality(String) COMMENT 'melt inclusions: whether they were rehomogenised',
    temperature String,
    tephra_name String,
    tephra_volcano_source String,
    tephra_volcano_number String COMMENT 'Smithsonian GVP volcano number',
    variables Array(LowCardinality(String)) COMMENT 'the quantities this batch reports (SiO2, Sr87_Sr86, Age, ...)',
    value_count UInt32 COMMENT 'rows of earthchem_values for this batch',

    sample_id String COMMENT 'PetDB''s id of the sample, 32 hex characters',
    sample_num UInt32 COMMENT 'PetDB''s numeric sample id',
    sample_code String COMMENT 'the sample''s PetDB code',
    sample_name String COMMENT 'the name the authors gave it',
    root_parent String COMMENT 'the top of the sample''s parent chain (a dredge, a core, a field station)',
    sample_material_code LowCardinality(String),
    sample_material LowCardinality(String),
    rock_class LowCardinality(String) COMMENT 'BASALT, PERIDOTITE, ANDESITE, ...',
    rock_type LowCardinality(String) COMMENT 'igneous:volcanic:mafic and the like',
    rock_texture String,
    taxon LowCardinality(String) COMMENT 'rock_type|rock_class of the first classification',
    taxons Array(Tuple(name String, type String)) COMMENT 'every classification of the sample',
    geologic_settings Array(LowCardinality(String)) COMMENT 'SPREADING_CENTER, CONVERGENT MARGIN, INTRAPLATE CRATON, ...',
    geo_features Array(Tuple(name String, type String)) COMMENT 'named features: ocean, ridge segment, country, craton, volcano',
    geologic_age LowCardinality(String) COMMENT 'era or period as published: JURASSIC, ARCHEAN, ...',
    expedition String COMMENT 'cruise or expedition code',
    sample_comment String,
    sample_identifiers Array(String) COMMENT 'other ids, as scheme|id: IGSN|10.58052/...',
    longitude Nullable(Float64),
    latitude Nullable(Float64),

    dataset_num UInt32 COMMENT 'PetDB''s table of the paper the batch is from',
    dataset_code String,
    dataset_title String,
    citation_id String,
    citation_num UInt32,
    citation_code LowCardinality(String) COMMENT 'AUTHOR, YEAR',
    citation_title String,
    citation_authors Array(String) COMMENT 'in author order',
    citation_journal LowCardinality(String),
    citation_volume String,
    citation_issue String,
    citation_pages String,
    citation_year Nullable(UInt16),
    citation_doi String,

    raw String COMMENT 'the API''s record as JSON, without its values' CODEC(ZSTD(3))
)
ENGINE = MergeTree
ORDER BY (analysis_type, analyzed_material, mineral_name, sample_num, batch_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
