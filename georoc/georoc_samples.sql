-- GEOROC, the geochemistry of igneous rocks, glasses, minerals and inclusions: one row per row of
-- the DIGIS precompiled files - one sample (or one mineral or inclusion analysis), with where it
-- was found, what it is, and its major oxides as columns.
--
-- GEOROC ("Geochemistry of Rocks of the Oceans and Continents") was built at the Max Planck
-- Institute for Chemistry in Mainz from 1996 and is now run by the DIGIS project at the
-- University of Göttingen. Its curators read the literature and transcribe every analysis of a
-- volcanic or mantle rock they can find; the precompiled files are the whole database, regrouped
-- into compilations (by tectonic setting, by rock type, by mineral, melt inclusions) and
-- published on GRO.data, Göttingen's Dataverse, under CC BY-SA 4.0. See the README for which
-- compilations are loaded and how they overlap.
--
-- The files are wide: a column per quantity, a few hundred of them, mostly empty. The major
-- oxides are copied here as columns (wt%, as published); every quantity, majors included, is a
-- row of georoc_values, joined on (file, row).
--
-- Coded values are kept as GEOROC publishes them: rock_type VOL volcanic, PLU plutonic, PER mantle
-- xenolith, MET metamorphic, SED, PEG, VEIN, ORE; material WR whole rock, GL volcanic glass, MIN
-- mineral or component (incl. groundmass), INC inclusion, LEACH; land_or_sea SAE subaerial, SAQ
-- subaquatic; alteration F fresh, S slightly, M moderately, E extensively, T almost totally
-- altered. A row that merged two analyses can carry both, as 'WR / GL'.
--
-- citations are GEOROC reference ids (georoc_references.id). A cell's own references, where it
-- names some, are kept on its georoc_values row.
ATTACH TABLE datasets.georoc_samples UUID '8e6f06fd-39e1-5bd6-b480-9a71261a9efa'
(
    compilation LowCardinality(String) COMMENT 'the GRO.data dataset: GEOROC Compilation: Convergent Margins, ... Minerals',
    file LowCardinality(String) COMMENT 'the CSV file within it, e.g. 2026-09-WSTPOX_AUSTRALIA.csv',
    row UInt32 COMMENT 'the data row within the file, from 1',
    unique_id String COMMENT 'GEOROC''s id of the row (UNIQUE_ID); the same sample has the same id in every compilation',
    sample_name String COMMENT 'as published; several names, each with its reference, when papers disagree',
    citations Array(UInt32) COMMENT 'georoc_references.id of every paper the row draws on',
    tectonic_setting LowCardinality(String),
    location String COMMENT 'a path from region to site: AUSTRALIA / WESTERN AUSTRALIA / BUNBURY BASALT',
    location_comment String,
    latitude Nullable(Float64) COMMENT 'the middle of latitude_min and latitude_max',
    longitude Nullable(Float64) COMMENT 'the middle of longitude_min and longitude_max',
    latitude_min Nullable(Float64),
    latitude_max Nullable(Float64),
    longitude_min Nullable(Float64),
    longitude_max Nullable(Float64),
    elevation_min Nullable(Float64) COMMENT 'metres; negative below sea level',
    elevation_max Nullable(Float64),
    land_or_sea LowCardinality(String) COMMENT 'SAE subaerial, SAQ subaquatic',
    rock_name LowCardinality(String) COMMENT 'BASALT, ANDESITE, PERIDOTITE, ...',
    rock_type LowCardinality(String) COMMENT 'VOL, PLU, PER, MET, SED, ...',
    rock_texture String,
    material LowCardinality(String) COMMENT 'WR, GL, MIN, INC, ...',
    mineral LowCardinality(String) COMMENT 'for a mineral or inclusion row: the mineral',
    alteration LowCardinality(String),
    age_min String COMMENT 'years, as published (MIN. AGE (YRS.)); can be a range or several values',
    age_max String,
    geological_age_prefix LowCardinality(String) COMMENT 'GEOL.: LOWER, UPPER, ...',
    geological_age LowCardinality(String) COMMENT 'AGE: CRETACEOUS, HOLOCENE, ...',
    eruption_day String,
    eruption_month String,
    eruption_year String,
    drill_depth_min String,
    drill_depth_max String,
    attributes Map(String, String) COMMENT 'any other descriptive column of the file, by its header',
    sio2 Nullable(Float64) COMMENT 'SiO2, wt%',
    tio2 Nullable(Float64),
    al2o3 Nullable(Float64),
    cr2o3 Nullable(Float64),
    fe2o3 Nullable(Float64),
    feo Nullable(Float64),
    feot Nullable(Float64) COMMENT 'total iron as FeO, wt%',
    cao Nullable(Float64),
    mgo Nullable(Float64),
    mno Nullable(Float64),
    nio Nullable(Float64),
    k2o Nullable(Float64),
    na2o Nullable(Float64),
    p2o5 Nullable(Float64),
    h2o Nullable(Float64),
    h2ot Nullable(Float64) COMMENT 'total water, wt%',
    co2 Nullable(Float64),
    loi Nullable(Float64) COMMENT 'loss on ignition, wt%',
    value_count UInt32 COMMENT 'rows of georoc_values for this row'
)
ENGINE = MergeTree
ORDER BY (compilation, file, row)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
