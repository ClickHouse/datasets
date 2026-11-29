-- Every structure in the Crystallography Open Database (crystallography.net): ~535,000 crystal
-- structures of minerals, inorganic compounds, organics and metal-organics, determined by X-ray,
-- neutron or electron diffraction and published in the literature - one row per CIF file.
--
-- The typed columns are parsed out of the CIF: who published it where (authors, title, journal,
-- year, DOI), what it is (formula, elements, mineral name), the unit cell, the space group, and the
-- experiment (temperature, radiation, R factors). Numbers are written in CIF with their standard
-- uncertainty in brackets - 7.8783(2) - and the columns hold the value without it; `cif` keeps the
-- file byte for byte, so the uncertainties, the atom coordinates, the anisotropic displacement
-- parameters and everything else are a parse away.
--
-- Missing values (`?` and `.` in CIF) are empty strings or NULL. Columns from tags that have an
-- older CIF 1.0 synonym read either: space_group_hm is _space_group_name_H-M_alt, else
-- _symmetry_space_group_name_H-M, and so on.
ATTACH TABLE datasets.cod_structures UUID 'fab7988f-0da6-5a12-813d-9fd04029eb23'
(
    cod_id UInt32 COMMENT 'COD id (seven digits); the entry is https://www.crystallography.net/cod/<cod_id>.html',
    file String COMMENT 'Path in the COD tree, e.g. 1/00/00/1000000.cif',
    file_size UInt64 COMMENT 'Bytes',
    file_mtime DateTime('UTC') COMMENT 'Modification time of the file on the COD rsync server; the update compares it',
    svn_revision Nullable(UInt32) COMMENT 'COD Subversion revision that last changed the file, from its $Revision$ header',
    svn_date Nullable(DateTime('UTC')) COMMENT 'When that revision was committed, from its $Date$ header',
    data_blocks UInt8 COMMENT 'Number of data_ blocks in the file; 1 for every COD entry',
    cod_database_code String COMMENT '_cod_database_code as written in the file; equals cod_id',
    duplicate_of Nullable(UInt32) COMMENT '_cod_duplicate_entry: the COD id this entry duplicates, if COD has marked it as a duplicate',
    fobs_code Nullable(UInt32) COMMENT '_cod_database_fobs_code: set when COD also holds the measured structure factors (the hkl module of the rsync server)',

    authors Array(String) COMMENT 'From _publ_author_name, in order, as written (usually Surname, Initials)',
    title String COMMENT '_publ_section_title',
    journal LowCardinality(String) COMMENT '_journal_name_full',
    year Nullable(UInt16) COMMENT '_journal_year',
    volume String,
    issue String,
    page_first String,
    page_last String,
    doi String COMMENT '_journal_paper_doi',

    formula_sum String COMMENT '_chemical_formula_sum, e.g. C5 H17 Al N2 O8 P2',
    formula_moiety String COMMENT '_chemical_formula_moiety',
    formula_weight Nullable(Float64) COMMENT 'g/mol',
    elements Array(LowCardinality(String)) COMMENT 'Element symbols in formula_sum, sorted; D (deuterium) appears as written',
    n_elements UInt8,
    mineral String COMMENT '_chemical_name_mineral, e.g. Quartz; empty for non-minerals',
    name_systematic String COMMENT '_chemical_name_systematic',
    name_common String COMMENT '_chemical_name_common',

    a Nullable(Float64) COMMENT 'Cell length a, angstrom',
    b Nullable(Float64) COMMENT 'angstrom',
    c Nullable(Float64) COMMENT 'angstrom',
    alpha Nullable(Float64) COMMENT 'Cell angle, degrees',
    beta Nullable(Float64) COMMENT 'degrees',
    gamma Nullable(Float64) COMMENT 'degrees',
    cell_volume Nullable(Float64) COMMENT 'Cubic angstrom',
    z Nullable(UInt16) COMMENT '_cell_formula_units_Z: formula units per cell',
    space_group_hm LowCardinality(String) COMMENT 'Hermann-Mauguin symbol as written, e.g. P 1 21/n 1',
    space_group_hall LowCardinality(String) COMMENT 'Hall symbol, e.g. -P 2yn',
    space_group_number Nullable(UInt16) COMMENT 'International Tables number, 1-230',
    crystal_system LowCardinality(String) COMMENT 'triclinic ... cubic (lower-cased); from _space_group_crystal_system or _symmetry_cell_setting',

    temperature Nullable(Float64) COMMENT 'Measurement temperature, kelvin (_diffrn_ambient_temperature, else _cell_measurement_temperature)',
    pressure Nullable(Float64) COMMENT 'Measurement pressure, kPa; mostly NULL (ambient)',
    radiation_type LowCardinality(String) COMMENT '_diffrn_radiation_type, as written: MoK\a, CuK\a, neutron, synchrotron, ...',
    wavelength Nullable(Float64) COMMENT 'angstrom',
    r_factor Nullable(Float64) COMMENT 'R1 for observed reflections (_refine_ls_R_factor_gt, else _obs), a fraction: 0.0584 is 5.84%',
    wr_factor Nullable(Float64) COMMENT 'wR2 (_refine_ls_wR_factor_ref), a fraction',
    goodness_of_fit Nullable(Float64) COMMENT '_refine_ls_goodness_of_fit_ref',
    density Nullable(Float64) COMMENT 'Calculated density, g/cm3 (_exptl_crystal_density_diffrn)',
    n_atom_sites UInt32 COMMENT 'Rows of the _atom_site_ loop: symmetry-independent atom sites, hydrogens included',

    cif String COMMENT 'The CIF file, byte for byte' CODEC(ZSTD(3))
)
ENGINE = MergeTree
ORDER BY cod_id
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
