-- The X-ray powder diffraction pattern of every AMCSD structure, as the AMCSD computes and publishes
-- it (dif.zip, made with XPOW): one row per pattern, the peaks as parallel arrays. These are the
-- reference patterns a measured diffractogram is matched against to identify the minerals in a
-- sample, and RIR (the reference intensity ratio against corundum) is what turns peak heights into
-- weight fractions.
--
-- Join to amcsd_structures on amcsd_id (kind = 'standard') for the formula, elements and atoms;
-- the citation is repeated here as the file gives it. Nearly all patterns are for Cu K-alpha1
-- (wavelength 1.541838 angstrom). 471 older files carry no multiplicity, cell volume, density or
-- RIR: those columns are NULL or empty for them.
--
--     -- Minerals with a strong peak at d = 3.34 angstrom (quartz's strongest line), by RIR.
--     SELECT name, amcsd_id, rir
--     FROM datasets.amcsd_powder_patterns
--     WHERE arrayExists((d, i) -> abs(d - 3.34) < 0.01 AND i > 50, d_spacing, intensity)
--     ORDER BY rir DESC NULLS LAST LIMIT 20
--
-- License: none stated by the AMCSD. The site asks for a citation: Downs, R.T. and Hall-Wallace,
-- M. (2003) The American Mineralogist Crystal Structure Database. American Mineralogist 88, 247-250;
-- for the patterns also Downs et al. (1993) American Mineralogist 78, 1104-1107 (XPOW).
ATTACH TABLE datasets.amcsd_powder_patterns UUID 'b658a6d9-d7cc-54a5-9a34-39e19d39f0e8'
(
    amcsd_id UInt32 COMMENT 'AMCSD id from the file name (0000130 -> 130); as amcsd_structures.amcsd_id',
    file_name String COMMENT 'File name in dif.zip, <name>__<id>.dif',
    file_time DateTime('UTC') COMMENT 'Modification time of the file inside the zip',
    name String COMMENT 'The name part of the file name: the mineral, or the formula of a synthetic phase',
    database_code String COMMENT '_database_code_amcsd as written inside the file',
    citation String COMMENT 'The citation block at the top of the file: name, authors, journal, title, locality, notes',
    a Float64 COMMENT 'Cell edge a in angstrom',
    b Float64,
    c Float64,
    alpha Float64 COMMENT 'Cell angle alpha in degrees',
    beta Float64,
    gamma Float64,
    space_group LowCardinality(String) COMMENT 'As written in the file, without spaces: ''P4/ncc''',
    wavelength Float64 COMMENT 'X-ray wavelength of the computed pattern in angstrom; 1.541838 (Cu K-alpha1) in all but two',
    cell_volume Nullable(Float64) COMMENT 'Cubic angstrom; NULL in the older layout',
    density Nullable(Float64) COMMENT 'g/cm3; NULL in the older layout',
    max_abs_intensity Nullable(Float64) COMMENT 'MAX. ABS. INTENSITY / VOLUME**2: the absolute intensity the 100 of the strongest peak stands for',
    rir Nullable(Float64) COMMENT 'Reference intensity ratio I/I(corundum); NULL in the older layout',
    two_theta Array(Float64) COMMENT 'Peak positions, degrees 2-theta, ascending',
    intensity Array(Float64) COMMENT 'Relative intensity of each peak, the strongest = 100',
    d_spacing Array(Float64) COMMENT 'Interplanar spacing of each peak in angstrom',
    h Array(Int16) COMMENT 'Miller index h of each peak',
    k Array(Int16),
    l Array(Int16),
    multiplicity Array(UInt16) COMMENT 'Multiplicity of each reflection; empty in the older layout',
    dif String COMMENT 'The whole .dif file, verbatim',
    source_url String COMMENT 'Where this load''s dif.zip came from',
    source_time DateTime('UTC') COMMENT 'When that copy of dif.zip was taken'
)
ENGINE = MergeTree
ORDER BY (amcsd_id, file_name)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
