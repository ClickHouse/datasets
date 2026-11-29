-- JARVIS-DFT: NIST's density-functional database of 3D and 2D materials - one row per calculated
-- material, with the structure and every property JARVIS publishes for it: OptB88vdW and TBmBJ band
-- gaps, formation energy and hull distance, elastic tensor, dielectric functions, DFPT piezoelectric
-- and infrared data, effective masses, Seebeck coefficients, spin-orbit spillage (topology), solar
-- efficiency (SLME), electric field gradients and superconducting Tc where computed.
--
-- `dataset` is the JARVIS dataset the row came from: dft_3d (bulk, 93,902 in the 2025-09-24 release)
-- or dft_2d (monolayers, 1,103 in the 2022-12-12 release, the newest). A property JARVIS did not
-- compute for a material is NULL (an empty array for the array columns) - in the source it is the
-- string 'na'.
ATTACH TABLE datasets.jarvis_dft UUID 'b0f7a60a-eb77-5871-9d25-2626f215b0aa'
(
    dataset LowCardinality(String) COMMENT 'dft_3d or dft_2d',
    jid String COMMENT 'JARVIS id, e.g. JVASP-1002 (silicon)',
    formula String,
    elements Array(LowCardinality(String)) COMMENT 'Distinct elements, sorted',
    nat UInt32 COMMENT 'Atoms in the cell',
    spg_number UInt16 COMMENT 'Space group number, 1-230',
    spg_symbol LowCardinality(String),
    crys LowCardinality(String) COMMENT 'Crystal system',
    dimensionality LowCardinality(String) COMMENT 'Bonded-network dimensionality, e.g. 3D-bulk, 2D-bulk (layered); empty for dft_2d',
    typ LowCardinality(String) COMMENT 'bulk or SingleLayer',
    func LowCardinality(String) COMMENT 'The functional of the relaxation: OptB88vdW',
    density Float64 COMMENT 'g/cm3',
    reference String COMMENT 'Where the starting structure came from, usually a Materials Project id (mp-149)',
    icsd String COMMENT 'ICSD ids of the matching experimental structure, where known',

    lattice_mat Array(Array(Float64)) COMMENT 'Lattice vectors as rows, angstrom',
    coords Array(Array(Float64)) COMMENT 'Site coordinates (cartesian if `cartesian`, else fractional)',
    site_elements Array(LowCardinality(String)),
    cartesian Bool,
    abc Array(Float64) COMMENT 'Lattice lengths, angstrom',
    angles Array(Float64) COMMENT 'Lattice angles, degrees',

    formation_energy_peratom Nullable(Float64) COMMENT 'eV/atom',
    optb88vdw_total_energy Nullable(Float64) COMMENT 'eV/atom',
    ehull Nullable(Float64) COMMENT 'Energy above the convex hull, eV/atom',
    exfoliation_energy Nullable(Float64) COMMENT 'meV/atom, for layered materials',

    optb88vdw_bandgap Nullable(Float64) COMMENT 'eV, OptB88vdW (a GGA; underestimates)',
    mbj_bandgap Nullable(Float64) COMMENT 'eV, TBmBJ meta-GGA (close to experiment)',
    hse_gap Nullable(Float64) COMMENT 'eV, HSE06 hybrid, for a few dozen materials',
    spillage Nullable(Float64) COMMENT 'Spin-orbit spillage; >= 0.5 flags a topologically non-trivial material',
    slme Nullable(Float64) COMMENT 'Spectroscopic limited maximum efficiency, %, a solar-cell figure of merit',
    avg_elec_mass Nullable(Float64) COMMENT 'Average electron effective mass at 300 K, m_e',
    avg_hole_mass Nullable(Float64),
    effective_masses_p Array(Float64) COMMENT 'Hole effective masses along the three axes at 300 K',
    effective_masses_n Array(Float64) COMMENT 'Electron effective masses along the three axes at 300 K',
    magmom_oszicar Nullable(Float64) COMMENT 'Magnetic moment, Bohr magnetons per cell',
    magmom_outcar Nullable(Float64),

    epsx Nullable(Float64) COMMENT 'Static dielectric constant along x, OptB88vdW (no local-field effects)',
    epsy Nullable(Float64),
    epsz Nullable(Float64),
    mepsx Nullable(Float64) COMMENT 'The same with TBmBJ',
    mepsy Nullable(Float64),
    mepsz Nullable(Float64),

    bulk_modulus_kv Nullable(Float64) COMMENT 'Voigt bulk modulus, GPa',
    shear_modulus_gv Nullable(Float64) COMMENT 'Voigt shear modulus, GPa',
    poisson Nullable(Float64),
    elastic_tensor Array(Array(Float64)) COMMENT '6x6 elastic tensor, GPa',
    modes Array(Float64) COMMENT 'Gamma-point phonon frequencies from the finite-difference elastic run, cm-1',

    dfpt_piezo_max_eij Nullable(Float64) COMMENT 'Largest piezoelectric stress coefficient, C/m2 (DFPT)',
    dfpt_piezo_max_dij Nullable(Float64) COMMENT 'Largest piezoelectric strain coefficient, pC/N',
    dfpt_piezo_max_dielectric Nullable(Float64) COMMENT 'Largest total dielectric constant (DFPT)',
    dfpt_piezo_max_dielectric_electronic Nullable(Float64),
    dfpt_piezo_max_dielectric_ionic Nullable(Float64),
    max_ir_mode Nullable(Float64) COMMENT 'Highest infrared-active mode, cm-1',
    min_ir_mode Nullable(Float64),
    max_efg Nullable(Float64) COMMENT 'Largest electric field gradient component, 10^21 V/m2',
    efg Array(Array(String)) COMMENT 'Per inequivalent site: element, Wyckoff letter, the nine EFG tensor components',

    n_seebeck Nullable(Float64) COMMENT 'n-type Seebeck coefficient, microvolt/K (BoltzTraP, 600 K, 10^20 /cm3)',
    p_seebeck Nullable(Float64),
    n_powerfact Nullable(Float64) COMMENT 'n-type power factor, microwatt/(m K2)',
    p_powerfact Nullable(Float64),
    ncond Nullable(Float64) COMMENT 'n-type conductivity over relaxation time',
    pcond Nullable(Float64),
    nkappa Nullable(Float64) COMMENT 'n-type electronic thermal conductivity over relaxation time',
    pkappa Nullable(Float64),
    tc_supercon Nullable(Float64) COMMENT 'Superconducting Tc from electron-phonon coupling, K',

    kpoint_length_unit Nullable(UInt32) COMMENT 'Converged k-point length parameter',
    encut Nullable(UInt32) COMMENT 'Converged plane-wave cutoff, eV',
    maxdiff_mesh Nullable(Float64),
    maxdiff_bz Nullable(Float64),
    raw_files Array(String) COMMENT 'The calculation archives on figshare: kind, file name, URL',
    xml_url String COMMENT 'The JARVIS-DFT web page (XML) of the material'
)
ENGINE = MergeTree
ORDER BY (dataset, jid)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
