-- Every crystal Google DeepMind's GNoME published (Merchant et al., "Scaling deep learning for materials
-- discovery", Nature 2023): the structures its graph networks proposed and DFT (PBE, Materials Project
-- settings) confirmed as stable or nearly so, one row per material. The summary table from
-- stable_materials_summary.csv joined with each material's relaxed cell from by_id.zip.
--
-- Licence: CC BY-NC 4.0 (LICENSE-gnome.txt beside this file). Redistributed here under the same terms:
-- credit Google DeepMind and the paper above, and no commercial use.
--
-- Column names follow the alexandria and oqmd tables (formula, elements, nsites, spacegroup, lattice,
-- species, positions, energy_per_atom, formation_energy, e_above_hull, band_gap). Energies are eV, per
-- atom where the name says so; lengths angstrom; positions fractional.
ATTACH TABLE datasets.gnome UUID '88b05720-e220-54a7-8e45-04b57a1335a5'
(
    material_id String COMMENT 'GNoME id, ten hex digits, e.g. 000006a8c4',
    composition String COMMENT 'Cell composition as GNoME writes it, element counts in alphabetical order, e.g. Cs1S6Zr3',
    formula String COMMENT 'Reduced formula, e.g. Cs(ZrS2)3',
    elements Array(LowCardinality(String)) COMMENT 'Distinct elements',
    nelements UInt8 COMMENT 'Number of distinct elements',
    nsites UInt32 COMMENT 'Atoms in the cell',
    volume Float64 COMMENT 'Cell volume, cubic angstrom',
    density Float64 COMMENT 'Density, g/cm3',
    point_group LowCardinality(String) COMMENT 'Point group (Hermann-Mauguin), e.g. 2/m',
    spacegroup_symbol LowCardinality(String) COMMENT 'Space group symbol, e.g. C2/m',
    spacegroup UInt16 COMMENT 'International space group number (1-230)',
    crystal_system LowCardinality(String) COMMENT 'triclinic, monoclinic, orthorhombic, tetragonal, trigonal, hexagonal or cubic',
    energy_uncorrected Float64 COMMENT 'Total DFT energy of the cell before the Materials Project compatibility corrections, eV',
    energy Float64 COMMENT 'Total energy of the cell with the corrections, eV',
    energy_per_atom Float64 COMMENT 'energy / nsites, eV/atom',
    formation_energy Float64 COMMENT 'Formation energy, eV/atom',
    decomposition_energy Float64 COMMENT 'Energy relative to the hull of all OTHER phases, eV/atom; negative means this phase is on the hull',
    e_above_hull Float64 COMMENT 'Distance above the convex hull of everything, GNoME included (Decomposition Energy Per Atom All), eV/atom; 0 is stable',
    e_above_hull_mp Float64 COMMENT 'Decomposition energy against the Materials Project hull alone, eV/atom; negative means new to MP',
    e_above_hull_mp_oqmd Float64 COMMENT 'Decomposition energy against the combined Materials Project + OQMD hull, eV/atom',
    dimensionality LowCardinality(String) COMMENT 'Dimensionality by the Cheon et al. method: 3D, 2D, 1D, 0D, intercalated ion, intercalated molecule; empty when not computed',
    band_gap Nullable(Float64) COMMENT 'PBE band gap, eV; NULL for the 28% of materials without one',
    is_train Nullable(Bool) COMMENT 'Whether the structure was in the training set of the released model; NULL when not stated',
    data_directory String COMMENT 'Where the calculation lived in GNoMEs own storage (names the discovery round)',
    a Float64 COMMENT 'Lattice parameter a, angstrom (from the CIF)',
    b Float64 COMMENT 'Lattice parameter b, angstrom',
    c Float64 COMMENT 'Lattice parameter c, angstrom',
    alpha Float64 COMMENT 'Lattice angle alpha, degrees',
    beta Float64 COMMENT 'Lattice angle beta, degrees',
    gamma Float64 COMMENT 'Lattice angle gamma, degrees',
    lattice Array(Array(Float64)) COMMENT 'Lattice vectors as rows of a 3x3 matrix, angstrom, rebuilt from a..gamma in the pymatgen orientation (c along z)',
    species Array(LowCardinality(String)) COMMENT 'Element of each site (the CIF is P1, so these are all the atoms of the cell)',
    positions Array(Array(Float64)) COMMENT 'Fractional coordinates of each site, parallel to species',
    cif String COMMENT 'The CIF file as published, written by pymatgen'
)
ENGINE = MergeTree
ORDER BY material_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
