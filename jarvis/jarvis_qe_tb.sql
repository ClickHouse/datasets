-- JARVIS-QETB training set: 829,576 Quantum ESPRESSO DFT calculations of elemental and binary
-- structures - strained, distorted and compressed as well as relaxed - with the energy, forces,
-- stress and band gap of each. NIST computed them to fit its universal tight-binding model (ThreeBodyTB,
-- Garrity and Choudhary 2021); they serve as well for training any interatomic potential.
--
-- One row per calculation. Values are as JARVIS published them; the dataset does not state the units
-- of energy_per_atom, final_energy, forces and stress, and they are not those of the other JARVIS
-- tables (final_energy is not natoms x energy_per_atom) - see the README.
ATTACH TABLE datasets.jarvis_qe_tb UUID '39f8cb9e-3003-5fcd-a78b-465fac40dbd7'
(
    jid String COMMENT 'e.g. JQE-209',
    formula String,
    elements Array(LowCardinality(String)),
    natoms UInt32,
    energy_per_atom Float64 COMMENT 'Total energy per atom',
    final_energy Float64 COMMENT 'Total energy of the cell',
    formation_energy_per_atom Nullable(Float64) COMMENT 'f_enp in the source',
    indirect_gap Nullable(Float64) COMMENT 'Indirect band gap, eV',
    spacegroup_symbol LowCardinality(String),
    spacegroup_number UInt16,
    crystal_system LowCardinality(String),
    forces Array(Array(Float64)) COMMENT 'Force on each atom',
    stress Array(Array(Float64)) COMMENT '3x3 stress tensor',
    lattice_mat Array(Array(Float64)),
    coords Array(Array(Float64)),
    site_elements Array(LowCardinality(String)),
    cartesian Bool,
    source_folder String COMMENT 'The calculation directory at NIST, which encodes how the structure was generated'
)
ENGINE = MergeTree
ORDER BY jid
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
