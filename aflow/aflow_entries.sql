-- Every entry of AFLOW (Automatic FLOW for materials discovery, Duke University): about three million
-- DFT calculations of inorganic compounds - the ICSD's experimental structures and the LIB1-LIB3
-- libraries of every unary, binary and ternary decoration of the common structure prototypes - with
-- the relaxed structure and energetics, a band gap for 108,689 of them and AEL elastic and AGL
-- thermal properties for 5,639. From the AFLUX search API, all 209 properties of every entry.
--
-- The typed columns are the properties most queries need; `record` is the whole entry as AFLUX
-- returned it, so nothing is lost (use JSONExtract on it for the rest, e.g. Wyckoff positions or
-- the k-point settings). A property AFLOW did not compute is NULL.
--
-- Licence: "free for scientific, academic and non-commercial purposes. Any other use is prohibited."
-- See LICENSE-aflow.txt.
ATTACH TABLE datasets.aflow_entries UUID '6ff9d9d9-ae27-53cb-981f-2dcf3778aba9'
(
    auid String COMMENT 'AFLOW unique id, e.g. aflow:0a1005f96a501d7c',
    aurl String COMMENT 'AFLOW URL of the calculation, e.g. aflowlib.duke.edu:AFLOWDATA/LIB3_WEB/Ca_svPd_pvPt/TBCC006.ABC',
    catalog LowCardinality(String) COMMENT 'ICSD (experimental structures), LIB0, LIB1 (unaries), LIB2 (binaries), LIB3 (ternaries)',
    compound String COMMENT 'Composition of the cell, e.g. Ca2Pd1Pt1',
    prototype String COMMENT 'The structure prototype it was decorated from, or the ICSD entry',
    species Array(LowCardinality(String)) COMMENT 'Elements, in AFLOW order',
    nspecies UInt8,
    natoms UInt32 COMMENT 'Atoms in the cell',
    composition Array(UInt32) COMMENT 'Atoms of each species in the cell',
    stoichiometry Array(Float64) COMMENT 'Fraction of each species',

    spacegroup_relax Nullable(UInt16) COMMENT 'Space group of the relaxed structure, 1-230',
    spacegroup_orig Nullable(UInt16) COMMENT 'Space group of the starting structure',
    pearson_symbol_relax LowCardinality(String),
    crystal_system LowCardinality(String),
    bravais_lattice_relax LowCardinality(String),
    prototype_label_relax String COMMENT 'AFLOW prototype label of the relaxed structure, e.g. A2BC_tP4_99_ab_a_b',
    prototype_params_list Array(String) COMMENT 'Names of the prototype''s free parameters, e.g. a, c/a, z1',
    prototype_params_values Array(Float64),
    geometry Array(Float64) COMMENT 'Relaxed lattice: a, b, c (angstrom), alpha, beta, gamma (degrees)',
    positions_fractional Array(Array(Float64)),
    positions_cartesian Array(Array(Float64)) COMMENT 'Angstrom',
    density Nullable(Float64) COMMENT 'g/cm3',
    volume_cell Nullable(Float64) COMMENT 'Cubic angstrom',
    volume_atom Nullable(Float64),

    energy_atom Nullable(Float64) COMMENT 'Total energy, eV/atom',
    enthalpy_atom Nullable(Float64) COMMENT 'eV/atom',
    enthalpy_formation_atom Nullable(Float64) COMMENT 'Formation enthalpy, eV/atom',
    enthalpy_formation_cce_300K_atom Nullable(Float64) COMMENT 'Formation enthalpy with the coordination corrected enthalpies correction at 300 K, eV/atom',
    enthalpy_formation_cce_0K_atom Nullable(Float64),
    entropic_temperature Nullable(Float64) COMMENT 'AFLOW entropic temperature, K',
    distance_hull Nullable(Float64) COMMENT 'Distance from the convex hull, eV/atom, where computed',
    egap Nullable(Float64) COMMENT 'Band gap, eV (PBE)',
    egap_fit Nullable(Float64) COMMENT 'Band gap fitted to experiment, eV',
    egap_type LowCardinality(String) COMMENT 'metal, insulator-direct or insulator-indirect',
    spin_atom Nullable(Float64) COMMENT 'Magnetization, Bohr magnetons per atom',

    ael_bulk_modulus_vrh Nullable(Float64) COMMENT 'AEL (elastic constants) bulk modulus, VRH, GPa',
    ael_shear_modulus_vrh Nullable(Float64) COMMENT 'GPa',
    ael_youngs_modulus_vrh Nullable(Float64) COMMENT 'GPa',
    ael_poisson_ratio Nullable(Float64),
    ael_elastic_anisotropy Nullable(Float64),
    ael_debye_temperature Nullable(Float64) COMMENT 'K',
    agl_debye Nullable(Float64) COMMENT 'AGL (quasi-harmonic Debye model) Debye temperature, K',
    agl_thermal_conductivity_300K Nullable(Float64) COMMENT 'Lattice thermal conductivity at 300 K, W/(m K)',
    agl_heat_capacity_cp_300K Nullable(Float64) COMMENT 'kB per cell',
    agl_thermal_expansion_300K Nullable(Float64) COMMENT '1/K',
    agl_gruneisen Nullable(Float64),

    bader_net_charges Array(Float64) COMMENT 'Bader charge of each atom, electrons',
    dft_type Array(LowCardinality(String)) COMMENT 'e.g. PAW_PBE',
    species_pp Array(LowCardinality(String)) COMMENT 'Pseudopotential of each species',
    ldau_type UInt8 COMMENT '0 when no +U was applied',
    ldau_u Array(Float64) COMMENT 'U of each species, eV',
    code LowCardinality(String) COMMENT 'e.g. vasp.4.6.35',
    aflow_version LowCardinality(String),
    aflowlib_date String COMMENT 'When the entry was (re)computed, as AFLOW writes it',

    record String COMMENT 'The whole entry as returned by AFLUX (JSON, all 209 properties)'
)
ENGINE = ReplacingMergeTree
ORDER BY auid
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
