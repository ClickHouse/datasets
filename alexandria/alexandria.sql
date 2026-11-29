-- Every entry of the Alexandria database (Schmidt, Marques et al., Ruhr-Universität Bochum): DFT-relaxed
-- inorganic crystals, one row per structure per functional. PBE covers 3D bulk, 2D layers and 1D chains;
-- PBEsol and SCAN recompute the same set of 3D compounds with two better functionals, under the same
-- material_id, so a PBE row and a SCAN row with one id are the same crystal relaxed twice.
--
-- The column names are shared with the gnome and oqmd tables (formula, elements, nsites, spacegroup,
-- lattice, species, positions, energy_per_atom, formation_energy, e_above_hull, band_gap), so the three
-- databases can be compared row for row. Energies are eV, per atom where the name says so; lengths are
-- angstrom; positions are fractional coordinates in the lattice vectors' basis.
ATTACH TABLE datasets.alexandria UUID '4e573785-0c40-5619-b6b3-98baf40ebbc6'
(
    functional LowCardinality(String) COMMENT 'Exchange-correlation functional: PBE, PBEsol or SCAN',
    dimensionality UInt8 COMMENT '3 for bulk crystals, 2 for layers, 1 for chains (only PBE has 2 and 1)',
    material_id String COMMENT 'Alexandria id, e.g. agm002582981; shared across functionals for the same crystal',
    formula String COMMENT 'Reduced formula as pymatgen writes it, e.g. Y2(ZnIn)3',
    elements Array(LowCardinality(String)) COMMENT 'Distinct elements, in the order the source lists them',
    nelements UInt8 COMMENT 'Number of distinct elements',
    nsites UInt32 COMMENT 'Atoms in the relaxed cell',
    spacegroup UInt16 COMMENT 'International space group number (1-230) of the relaxed structure',
    prototype_id String COMMENT 'Structural prototype, e.g. A2B3C3_1533_spg47',
    lattice Array(Array(Float64)) COMMENT 'Lattice vectors as rows of a 3x3 matrix, angstrom',
    a Float64 COMMENT 'Lattice parameter a, angstrom',
    b Float64 COMMENT 'Lattice parameter b, angstrom',
    c Float64 COMMENT 'Lattice parameter c, angstrom',
    alpha Float64 COMMENT 'Lattice angle alpha, degrees',
    beta Float64 COMMENT 'Lattice angle beta, degrees',
    gamma Float64 COMMENT 'Lattice angle gamma, degrees',
    volume Float64 COMMENT 'Cell volume, cubic angstrom',
    species Array(LowCardinality(String)) COMMENT 'Element of each site; every site is fully occupied by one element',
    positions Array(Array(Float64)) COMMENT 'Fractional coordinates of each site, parallel to species',
    magmoms Array(Float64) COMMENT 'Magnetic moment on each site, Bohr magnetons',
    charges Array(Float64) COMMENT 'Valence charge on each site as VASP integrates it, electrons',
    forces Array(Array(Float64)) COMMENT 'Residual force on each site after relaxation, eV/angstrom',
    stress Array(Array(Float64)) COMMENT 'Residual stress tensor, kbar',
    energy Float64 COMMENT 'Total DFT energy of the cell, eV',
    energy_corrected Float64 COMMENT 'Total energy after the (tiny) pymatgen correction, eV',
    correction Float64 COMMENT 'energy_corrected - energy, eV',
    energy_per_atom Float64 COMMENT 'energy / nsites, eV/atom',
    formation_energy Float64 COMMENT 'Formation energy from the elemental references of the same functional, eV/atom',
    e_above_hull Float64 COMMENT 'Distance above the convex hull of this functional, eV/atom; 0 means thermodynamically stable',
    e_phase_separation Float64 COMMENT 'Energy relative to the hull without this entry, eV/atom; negative for entries that define the hull',
    decomposition Array(String) COMMENT 'The hull phases this composition decomposes into',
    band_gap Float64 COMMENT 'Fundamental (indirect) band gap, eV; 0 for metals',
    band_gap_direct Float64 COMMENT 'Direct band gap, eV',
    total_magnetization Float64 COMMENT 'Total magnetisation of the cell, Bohr magnetons',
    dos_ef Float64 COMMENT 'Density of states at the Fermi level, as the source reports it (dos_ef)',
    location String COMMENT 'Path of the calculation in the authors workflow; names the generation campaign',
    run_timestamp Nullable(DateTime64(6)) COMMENT 'When the calculation ran; only in the PBE 3D release',
    file LowCardinality(String) COMMENT 'Source file, e.g. pbe/2025.07.02/alexandria_00057.json.bz2'
)
ENGINE = MergeTree
ORDER BY (functional, dimensionality, material_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
