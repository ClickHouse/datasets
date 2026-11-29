-- Thermodynamic stability of every Materials Project material, once per functional mixing scheme:
-- one row per (material, thermo_type). From the `thermo` Delta table.
--
--   GGA_GGA+U          the classic MP hull: GGA, with +U for transition-metal oxides and fluorides
--   r2SCAN             the r2SCAN meta-GGA hull; every GNoME material is here and only here
--   GGA_GGA+U_R2SCAN   the mixed scheme MP uses by default, r2SCAN energies where they exist
--
-- The summary table carries the default scheme's numbers; this one lets you compare them. The
-- `entries` field (the full ComputedStructureEntry of every calculation) is not loaded.
ATTACH TABLE datasets.materials_project_thermo UUID 'f7f34d96-42bb-5983-be2d-f384aadb4d73'
(
    material_id String COMMENT 'Materials Project id, alphabetical form, e.g. mp-aaaaaaft',
    legacy_material_id String COMMENT 'Integer form, e.g. mp-149, where one exists',
    thermo_type LowCardinality(String) COMMENT 'GGA_GGA+U, r2SCAN or GGA_GGA+U_R2SCAN',
    formula_pretty String,
    chemsys String,
    elements Array(LowCardinality(String)),
    nelements UInt8,
    nsites UInt32,
    spacegroup_number UInt16,
    energy_type LowCardinality(String) COMMENT 'The functional of the energy used: GGA, GGA+U or r2SCAN',
    entry_types Array(LowCardinality(String)),
    energy_per_atom Nullable(Float64) COMMENT 'Corrected total energy, eV/atom',
    uncorrected_energy_per_atom Nullable(Float64),
    energy_uncertainty_per_atom Nullable(Float64) COMMENT 'Spelled energy_uncertainy_per_atom in the source',
    formation_energy_per_atom Nullable(Float64) COMMENT 'eV/atom',
    energy_above_hull Nullable(Float64) COMMENT 'eV/atom; 0 means on the hull',
    is_stable Nullable(Bool),
    equilibrium_reaction_energy_per_atom Nullable(Float64),
    decomposition_enthalpy Nullable(Float64) COMMENT 'eV/atom',
    decomposes_to Array(Tuple(material_id String, formula String, amount Float64)),
    decomposition_enthalpy_decomposes_to Array(Tuple(material_id String, formula String, amount Float64)),
    deprecated Bool,
    last_updated DateTime64(6, 'UTC'),
    batch_id LowCardinality(String),
    license LowCardinality(String) COMMENT 'BY-C (CC BY 4.0) or BY-NC (CC BY-NC 4.0, the GNoME materials)'
)
ENGINE = MergeTree
ORDER BY (material_id, thermo_type)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
