-- Every crystal structure in the American Mineralogist Crystal Structure Database: one row per CIF
-- file in the AMCSD's bulk archive (cif.zip). About 21,500 structures of some 9,000 minerals and
-- synthetic phases, every structure published in American Mineralogist, The Canadian Mineralogist,
-- European Journal of Mineralogy and Physics and Chemistry of Minerals since the 1910s, plus
-- selected sets from other journals, each as the AMCSD's own standardised CIF; and, for about 1% of
-- ids, the CIF the authors deposited (kind = 'original').
--
-- Numbers are parsed from the CIF with their standard uncertainty dropped: 7.176(3) is 7.176. A
-- value the file does not give is NULL. The atom arrays are parallel - atom_label[i] sits at
-- (atom_x[i], atom_y[i], atom_z[i]) in fractions of the cell - except in a handful of source files
-- that list atoms without coordinates, where the coordinate arrays are shorter (see README). The
-- whole file is in `cif`, so anything not broken out here (anisotropic displacement, refinement
-- statistics in the originals) is still available.
--
-- Licence: none stated by the AMCSD. The site asks for a citation: Downs, R.T. and Hall-Wallace,
-- M. (2003) The American Mineralogist Crystal Structure Database. American Mineralogist 88, 247-250.
ATTACH TABLE datasets.amcsd_structures UUID '15f7f1c1-7f81-5bf7-9ec3-454570cda2f3'
(
    amcsd_id UInt32 COMMENT 'AMCSD id from the file name (0000130 -> 130); the structure page is https://www.rruff.net/amcsd/ and the id is printed with 7 digits',
    kind LowCardinality(String) COMMENT 'standard: the AMCSD standardised CIF; original: the CIF as deposited by the authors, parsed from its first data block',
    file_name String COMMENT 'File name in cif.zip, <name>__<id>.cif or <name>__original__<id>.cif; unique',
    file_time DateTime('UTC') COMMENT 'Modification time of the file inside the zip (when the AMCSD last regenerated it, not when the structure was published)',
    name String COMMENT 'The name part of the file name: the mineral, or the formula of a synthetic phase',
    database_code String COMMENT '_database_code_amcsd as written inside the file. Differs from amcsd_id in 17 files (an off-by-one in the source) and is empty in the originals',
    mineral String COMMENT '_chemical_name_mineral; empty for synthetic phases',
    formula_title String COMMENT '_amcsd_formula_title: the formula used as a title for synthetic phases',
    formula_sum String COMMENT '_chemical_formula_sum, e.g. ''(K U) As O9 H6''',
    elements Array(LowCardinality(String)) COMMENT 'Distinct element symbols in formula_sum, sorted',
    authors Array(String) COMMENT '_publ_author_name, in order, as written (''Ross M'')',
    journal LowCardinality(String) COMMENT '_journal_name_full',
    volume String COMMENT '_journal_volume',
    year Nullable(UInt16) COMMENT '_journal_year: the year the structure was published',
    page_first String,
    page_last String,
    title String COMMENT '_publ_section_title: the title of the paper',
    locality String COMMENT '_chemical_compound_source: where the specimen came from, or ''Synthetic''',
    a Nullable(Float64) COMMENT 'Cell edge a in angstrom',
    b Nullable(Float64) COMMENT 'Cell edge b in angstrom',
    c Nullable(Float64) COMMENT 'Cell edge c in angstrom',
    alpha Nullable(Float64) COMMENT 'Cell angle alpha in degrees',
    beta Nullable(Float64) COMMENT 'Cell angle beta in degrees',
    gamma Nullable(Float64) COMMENT 'Cell angle gamma in degrees',
    cell_volume Nullable(Float64) COMMENT 'Cell volume in cubic angstrom',
    density Nullable(Float64) COMMENT '_exptl_crystal_density_diffrn: density computed from the structure, g/cm3',
    space_group LowCardinality(String) COMMENT 'Hermann-Mauguin symbol as written, with spaces: ''P 1 21/c 1'', ''F d 3 m''',
    crystal_system LowCardinality(String) COMMENT 'Derived from space_group: triclinic, monoclinic, orthorhombic, tetragonal, trigonal, hexagonal or cubic; empty without a symbol',
    symops Array(String) COMMENT 'Symmetry operations, ''x,y,z'' first',
    atom_label Array(String) COMMENT 'Atom site labels (''Fe1'', ''O-H3'', ''Wat1'')',
    atom_x Array(Nullable(Float64)) COMMENT 'Fractional x of each site',
    atom_y Array(Nullable(Float64)) COMMENT 'Fractional y of each site',
    atom_z Array(Nullable(Float64)) COMMENT 'Fractional z of each site',
    atom_occupancy Array(Nullable(Float64)) COMMENT 'Site occupancy; empty array when the file gives none (all sites full)',
    atom_u_iso Array(Nullable(Float64)) COMMENT 'Isotropic (or equivalent) displacement Uiso in square angstrom; empty when not given',
    cif String COMMENT 'The whole CIF file, verbatim',
    source_url String COMMENT 'Where this load''s cif.zip was downloaded from: the live rruff.net archive or an Internet Archive capture of it',
    source_time DateTime('UTC') COMMENT 'Last-Modified of the live file, or the time of the Internet Archive capture'
)
ENGINE = MergeTree
ORDER BY (amcsd_id, file_name)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
