-- JARVIS-FF: classical interatomic potentials put to the test. For each potential in the NIST
-- Interatomic Potentials Repository that LAMMPS can run (EAM, MEAM, Tersoff, ReaxFF, COMB, ...), NIST
-- relaxed every crystal of its elements from the Materials Project and computed the elastic
-- constants, vacancy and surface energies and phonons - so that a potential can be judged against DFT
-- before anyone uses it. One row per (potential, structure).
ATTACH TABLE datasets.jarvis_ff UUID 'f19817dd-5fcd-5a13-bd38-f155ec63bd61'
(
    jid String COMMENT 'JARVIS-FF id, e.g. JLMP-1105',
    potential LowCardinality(String) COMMENT 'The potential file, e.g. alpb-setfl.eam.alloy; the extension is the LAMMPS pair style',
    formula String,
    elements Array(LowCardinality(String)),
    spg_symbol LowCardinality(String) COMMENT 'Space group of the relaxed structure',
    reference String COMMENT 'Materials Project id of the starting structure',
    bulk_modulus_kv Nullable(Float64) COMMENT 'Voigt bulk modulus, GPa',
    shear_modulus_gv Nullable(Float64) COMMENT 'Voigt shear modulus, GPa',
    bulk_modulus_reuss Nullable(Float64),
    shear_modulus_reuss Nullable(Float64),
    poisson_ratio Nullable(Float64),
    universal_anisotropy Nullable(Float64),
    elastic_tensor Array(Array(Float64)) COMMENT '6x6 elastic tensor, GPa',
    vacancy_data Array(String) COMMENT 'Vacancy formation energies: element, Wyckoff multiplicity, energy in eV',
    surface_data Array(String) COMMENT 'Surface energies: Miller index, energy in J/m2',
    phonons_available Bool,
    lattice_mat Array(Array(Float64)) COMMENT 'Relaxed structure: lattice vectors, angstrom',
    coords Array(Array(Float64)),
    site_elements Array(LowCardinality(String)),
    cartesian Bool,
    initial_lattice_mat Array(Array(Float64)) COMMENT 'The starting structure',
    initial_coords Array(Array(Float64))
)
ENGINE = MergeTree
ORDER BY jid
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
