-- Every material in the Materials Project: one row per material, with the properties the Materials
-- Project's own summary collection aggregates from its other collections - the relaxed structure,
-- symmetry, energetics and phase stability, band structure, magnetism, elastic moduli, dielectric
-- and surface properties. From the `summary` Delta table in the public materialsproject-build bucket.
--
-- material_id is MP's new alphabetical form (mp-aaaaaaft); legacy_material_id is the integer form
-- everyone cites (mp-149, silicon) for the materials that have one - see the README.
--
-- Two licences live in this table: `license` is 'BY-C' (CC BY 4.0) for MP's own materials and
-- 'BY-NC' (CC BY-NC 4.0, non-commercial) for the 117 k materials from Google DeepMind's GNoME.
ATTACH TABLE datasets.materials_project_summary UUID '0425835d-6831-5e74-882c-224b80240971'
(
    material_id String COMMENT 'Materials Project id in the alphabetical form, e.g. mp-aaaaaaft',
    legacy_material_id String COMMENT 'The same id in the integer form, e.g. mp-149, for ids up to mp-3347529; equal to material_id for newer materials',
    material_number UInt64 COMMENT 'The id as a number: base-26 decoding of the letters (mp-aaaaaaft = 149)',
    formula_pretty String COMMENT 'Reduced formula, e.g. Fe2O3',
    formula_anonymous LowCardinality(String) COMMENT 'Formula with elements replaced by letters, e.g. A2B3',
    chemsys String COMMENT 'Elements joined by dashes, sorted, e.g. Fe-O',
    elements Array(LowCardinality(String)),
    nelements UInt8,
    nsites UInt32 COMMENT 'Atoms in the unit cell of the relaxed structure',
    composition Map(String, Float64) COMMENT 'Atoms of each element in the cell',
    composition_reduced Map(String, Float64),
    volume Float64 COMMENT 'Cell volume, cubic angstrom',
    density Float64 COMMENT 'g/cm3',
    density_atomic Float64 COMMENT 'Volume per atom, cubic angstrom',

    crystal_system LowCardinality(String) COMMENT 'Triclinic ... Cubic',
    spacegroup_symbol LowCardinality(String) COMMENT 'Hermann-Mauguin symbol, e.g. Fd-3m',
    spacegroup_number UInt16 COMMENT '1-230',
    point_group LowCardinality(String),

    lattice_a Float64 COMMENT 'Lattice parameters of the relaxed cell, angstrom and degrees',
    lattice_b Float64,
    lattice_c Float64,
    lattice_alpha Float64,
    lattice_beta Float64,
    lattice_gamma Float64,
    lattice_matrix Array(Array(Float64)) COMMENT 'Lattice vectors as rows, angstrom',
    site_species Array(LowCardinality(String)) COMMENT 'Element of each site (the first species; MP structures are ordered)',
    site_frac_coords Array(Array(Float64)) COMMENT 'Fractional coordinates of each site',
    site_magmoms Array(Nullable(Float64)) COMMENT 'Magnetic moment of each site, Bohr magnetons, where computed',
    structure String COMMENT 'The relaxed structure as pymatgen JSON (Structure.from_dict)',

    energy_per_atom Nullable(Float64) COMMENT 'Corrected total energy, eV/atom',
    uncorrected_energy_per_atom Nullable(Float64),
    formation_energy_per_atom Nullable(Float64) COMMENT 'eV/atom',
    energy_above_hull Nullable(Float64) COMMENT 'Distance from the convex hull, eV/atom; 0 means stable',
    is_stable Nullable(Bool),
    equilibrium_reaction_energy_per_atom Nullable(Float64) COMMENT 'For stable phases: how far below the hull of the others, eV/atom',
    decomposes_to Array(Tuple(material_id String, formula String, amount Float64)) COMMENT 'Phases an unstable material decomposes to',

    band_gap Nullable(Float64) COMMENT 'eV',
    cbm Nullable(Float64) COMMENT 'Conduction band minimum, eV',
    vbm Nullable(Float64) COMMENT 'Valence band maximum, eV',
    efermi Nullable(Float64) COMMENT 'Fermi energy, eV',
    is_gap_direct Nullable(Bool),
    is_metal Nullable(Bool),

    is_magnetic Nullable(Bool),
    ordering LowCardinality(String) COMMENT 'NM, FM, FiM or AFM',
    total_magnetization Nullable(Float64) COMMENT 'Bohr magnetons per cell',
    total_magnetization_normalized_vol Nullable(Float64),
    total_magnetization_normalized_formula_units Nullable(Float64),
    num_magnetic_sites Nullable(UInt32),
    num_unique_magnetic_sites Nullable(UInt32),
    types_of_magnetic_species Array(LowCardinality(String)),

    bulk_modulus_voigt Nullable(Float64) COMMENT 'GPa, for the 13 k materials with an elastic tensor',
    bulk_modulus_reuss Nullable(Float64),
    bulk_modulus_vrh Nullable(Float64),
    shear_modulus_voigt Nullable(Float64),
    shear_modulus_reuss Nullable(Float64),
    shear_modulus_vrh Nullable(Float64),
    universal_anisotropy Nullable(Float64),
    homogeneous_poisson Nullable(Float64),

    dielectric_total Nullable(Float64) COMMENT 'Total dielectric constant (e_total)',
    dielectric_ionic Nullable(Float64),
    dielectric_electronic Nullable(Float64),
    refractive_index Nullable(Float64) COMMENT 'n',
    piezo_eij_max Nullable(Float64) COMMENT 'Largest piezoelectric modulus, C/m2',

    weighted_surface_energy Nullable(Float64) COMMENT 'J/m2',
    weighted_surface_energy_ev_per_ang2 Nullable(Float64),
    weighted_work_function Nullable(Float64) COMMENT 'eV',
    surface_anisotropy Nullable(Float64),
    shape_factor Nullable(Float64),
    has_reconstructed Nullable(Bool),

    possible_species Array(String) COMMENT 'Oxidation states assigned to the elements, e.g. O2-',
    theoretical Bool COMMENT 'True when no experimental (ICSD) structure matches',
    database_ids Map(String, Array(String)) COMMENT 'Matching entries in other databases: icsd, pauling',
    has_props Array(LowCardinality(String)) COMMENT 'Which other MP collections hold data for this material',
    task_ids Array(String) COMMENT 'The calculations behind this material',
    deprecated Bool,
    deprecation_reasons Array(LowCardinality(String)),
    warnings Array(String),
    last_updated DateTime64(6, 'UTC'),
    batch_id LowCardinality(String) COMMENT 'The calculation campaign; gnome_r2scan_statics is GNoME',
    license LowCardinality(String) COMMENT 'BY-C (CC BY 4.0) or BY-NC (CC BY-NC 4.0, the GNoME materials)'
)
ENGINE = MergeTree
ORDER BY material_id
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
