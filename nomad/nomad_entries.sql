-- Every public entry in NOMAD, the materials-science data repository run by the FAIRmat
-- consortium (nomad-lab.eu): one row per calculation or measurement - ~19.4 million in November
-- 2026, most of them DFT calculations from VASP, Quantum ESPRESSO, FHI-aims, exciting and friends,
-- including the whole of AFLOW, OQMD, Alexandria and a mirror of the Materials Project.
--
-- The row is NOMAD's search-index record for the entry: who uploaded it and when, which code and
-- parser, what material it is (formula, elements, symmetry), which method (functional, basis set,
-- workflow) and a summary of what was computed (lattice of the original structure, band gaps,
-- geometry-optimisation convergence, the list of available properties). NOMAD stores everything in
-- SI units; the typed columns here are converted to the units a materials scientist reads
-- (angstrom, degrees, eV), and `raw` keeps the record exactly as the API returned it.
--
-- Not here: the archive (the parsed calculation itself - total energies, forces, positions, DOS,
-- band structures, trajectories) and the raw uploaded files. See README.md.
ATTACH TABLE datasets.nomad_entries UUID 'bbae5fef-af3f-55b6-9df2-761d22ae11ec'
(
    entry_id String COMMENT 'NOMAD entry id (28 characters); the entry is https://nomad-lab.eu/prod/v1/gui/entry/id/<entry_id>',
    upload_id String COMMENT 'The upload the entry belongs to; one upload holds from one to hundreds of thousands of entries',
    upload_name String COMMENT 'Name the uploader gave the upload; empty if none',
    entry_name String COMMENT 'Display name NOMAD derives from formula, code and workflow, e.g. HfV2Al VASP GeometryOptimization simulation; empty for older entries',
    entry_type LowCardinality(String) COMMENT 'e.g. VASP GeometryOptimization, VASP DFT SinglePoint, Workflow; empty for older entries',
    origin LowCardinality(String) COMMENT 'Where the data comes from: an external database (AFLOW, OQMD, Materials Project) or else the main author''s name',
    main_author String COMMENT 'The uploader',
    authors Array(String) COMMENT 'Main author and co-authors',
    dataset_names Array(String) COMMENT 'NOMAD datasets the entry is part of, e.g. Alexandria PBE',
    dataset_ids Array(String) COMMENT 'Ids of those datasets, same order',
    dataset_dois Array(String) COMMENT 'DOIs of those datasets, same order; empty string where a dataset has none',
    references Array(String) COMMENT 'URLs the uploader gave: papers, the source database',
    comment String COMMENT 'Free-text comment from the upload',
    mainfile String COMMENT 'Path of the file the entry was parsed from, inside the upload',
    parser_name LowCardinality(String) COMMENT 'The NOMAD parser that read it, e.g. parsers/vasp, electronicparsers:vasp_parser_entry_point',
    domain LowCardinality(String) COMMENT 'dft, ems, nexus, ...; empty for schema-only entries',
    external_db LowCardinality(String) COMMENT 'AFLOW, OQMD, Materials Project, ... when the entry mirrors one; else empty',
    external_id String COMMENT 'The entry''s id in that database, where given (e.g. mp-1234)',
    nomad_version LowCardinality(String) COMMENT 'NOMAD version that last processed it',
    processed Bool COMMENT 'Whether processing succeeded',
    entry_create_time Nullable(DateTime64(3, 'UTC')),
    upload_create_time Nullable(DateTime64(3, 'UTC')),
    publish_time Nullable(DateTime64(3, 'UTC')) COMMENT 'When the upload was published; NULL on many older entries, which predate the field',
    last_processing_time Nullable(DateTime64(3, 'UTC')),

    material_id String COMMENT 'NOMAD material id: entries of the same structure share it; empty if no 3D/2D/1D structure was recognised',
    material_name String COMMENT 'Common name where known, e.g. silicon',
    formula_hill String COMMENT 'Chemical formula in Hill order, e.g. AlHfV2',
    formula_reduced String,
    formula_descriptive String COMMENT 'Formula as conventionally written, e.g. HfV2Al',
    formula_anonymous LowCardinality(String) COMMENT 'Stoichiometry with letters, e.g. A2BC',
    elements Array(LowCardinality(String)) COMMENT 'Element symbols, sorted',
    n_elements UInt8,
    structural_type LowCardinality(String) COMMENT 'bulk, surface, 2D, 1D, molecule / cluster, atom, unavailable',
    dimensionality LowCardinality(String) COMMENT '0D to 3D; empty when not determined',
    building_block LowCardinality(String) COMMENT 'For 2D/1D systems: monolayer, surface, 2D material, ...',
    crystal_system LowCardinality(String) COMMENT 'triclinic ... cubic; empty for non-periodic systems',
    bravais_lattice LowCardinality(String) COMMENT 'Pearson-style lattice symbol, e.g. cF, tI, hR',
    space_group_number Nullable(UInt16) COMMENT 'International Tables number, 1-230',
    space_group_symbol LowCardinality(String) COMMENT 'Short Hermann-Mauguin symbol, e.g. Fm-3m',
    point_group LowCardinality(String),
    hall_number Nullable(UInt16),
    prototype_formula LowCardinality(String) COMMENT 'AFLOW prototype the structure matched, e.g. NaCl',
    prototype_aflow_id LowCardinality(String) COMMENT 'e.g. AB_cF8_225_a_b',
    strukturbericht LowCardinality(String) COMMENT 'Strukturbericht designation where the prototype has one, e.g. B1',
    structure_name LowCardinality(String) COMMENT 'Common structure name, e.g. rock salt, perovskite',

    method_name LowCardinality(String) COMMENT 'DFT, GW, DMFT, BSE, TB, EELS, XPS, ...; empty for non-simulation entries',
    workflow_name LowCardinality(String) COMMENT 'SinglePoint, GeometryOptimization, MolecularDynamics, ...',
    program_name LowCardinality(String) COMMENT 'The code: VASP, Quantum Espresso, FHI-aims, exciting, ...',
    program_version String,
    xc_functional_type LowCardinality(String) COMMENT 'Rung of Jacob''s ladder: LDA, GGA, meta-GGA, hybrid, ...',
    xc_functional_names Array(LowCardinality(String)) COMMENT 'libxc names, e.g. GGA_X_PBE, GGA_C_PBE',
    basis_set_type LowCardinality(String) COMMENT 'plane waves, numeric AOs, gaussians, (L)APW+lo, ...',
    core_electron_treatment LowCardinality(String) COMMENT 'pseudopotential, full all electron, ...',
    relativity_method LowCardinality(String),
    spin_polarized Nullable(Bool),
    van_der_waals_method LowCardinality(String),

    available_properties Array(LowCardinality(String)) COMMENT 'What NOMAD extracted, e.g. electronic.dos_electronic, geometry_optimization, vibrational.phonon_dispersion',
    n_calculations Nullable(UInt32) COMMENT 'Single-point calculations in the entry (steps of an optimisation, MD frames)',
    n_sites Nullable(UInt32) COMMENT 'Atoms in the original structure''s cell',
    cell_volume Nullable(Float64) COMMENT 'Volume of the original structure''s cell, cubic angstrom',
    a Nullable(Float64) COMMENT 'Lattice parameter a of the original structure, angstrom',
    b Nullable(Float64) COMMENT 'angstrom',
    c Nullable(Float64) COMMENT 'angstrom',
    alpha Nullable(Float64) COMMENT 'Lattice angle, degrees',
    beta Nullable(Float64) COMMENT 'degrees',
    gamma Nullable(Float64) COMMENT 'degrees',
    band_gaps Array(Float64) COMMENT 'Band gap(s) in eV, one per spin channel / provenance as NOMAD lists them; empty if none computed',
    final_energy_difference Nullable(Float64) COMMENT 'Energy change in the last geometry-optimisation step, eV',
    final_force_maximum Nullable(Float64) COMMENT 'Largest force at the end of a geometry optimisation, eV/angstrom',

    raw String COMMENT 'The entry exactly as entries/query returned it (JSON, SI units)'
)
ENGINE = MergeTree
ORDER BY (upload_id, entry_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
