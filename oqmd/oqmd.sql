-- The Open Quantum Materials Database (Wolverton group, Northwestern University), one row per material as
-- OQMD itself reports it: every formation energy of the 'standard' fit, joined with its entry, the
-- calculation it came from, that calculation's relaxed output structure and the structure's atoms. This
-- is the table to start from; the oqmd_* tables beside it are the database's own tables, unchanged.
--
-- Column names follow the alexandria and gnome tables (formula, elements, nsites, spacegroup, lattice,
-- species, positions, energy_per_atom, formation_energy, e_above_hull, band_gap), so the three can be
-- compared. OQMD is PBE (GGA+U for some transition-metal oxides), like Alexandria and GNoME. Energies are
-- eV, per atom where the name says so; lengths angstrom; positions fractional.
ATTACH TABLE datasets.oqmd UUID '75164e08-32ae-524d-b52c-00bb8a9e54a6'
(
    entry_id UInt32 COMMENT 'OQMD entry id: https://oqmd.org/materials/entry/<entry_id>',
    calculation_id UInt32 COMMENT 'The calculation the formation energy comes from (oqmd_calculations.id)',
    structure_id UInt32 COMMENT 'Its relaxed output structure (oqmd_structures.id); 0 for the handful without one',
    duplicate_of_id UInt32 COMMENT 'The entry this one duplicates; equal to entry_id for an original, 0 when not set',
    is_duplicate Bool COMMENT 'duplicate_of_id is set and differs from entry_id: the same crystal as another entry. The OQMD website lists only non-duplicates',
    label String COMMENT 'Entry label, e.g. icsd-3 for an ICSD structure, or the prototype decoration it came from',
    source LowCardinality(String) COMMENT 'The library the entry belongs to, from its path: icsd, prototypes, or a project directory (griesemer, jiangang, mixed_anions, ...)',
    prototype LowCardinality(String) COMMENT 'Structural prototype, e.g. NaCl, CsCl, L1_2; empty when none',
    reference_id UInt32 COMMENT 'Literature reference of an ICSD structure (oqmd_publications.id), 0 when none',
    composition String COMMENT 'Composition as qmpy writes it, element counts in alphabetical order, e.g. Fe2 O3',
    formula String COMMENT 'The same without spaces, e.g. Fe2O3 (not pymatgen ordering: join to other databases on the sorted species instead)',
    elements Array(LowCardinality(String)) COMMENT 'Distinct elements, sorted',
    nelements UInt8 COMMENT 'Number of distinct elements',
    nsites UInt32 COMMENT 'Atoms in the cell',
    spacegroup UInt16 COMMENT 'International space group number (1-230) of the relaxed structure; 0 when OQMD did not determine one',
    lattice Array(Array(Float64)) COMMENT 'Lattice vectors as rows of a 3x3 matrix, angstrom',
    volume Float64 COMMENT 'Cell volume, cubic angstrom',
    species Array(LowCardinality(String)) COMMENT 'Element of each site',
    positions Array(Array(Float64)) COMMENT 'Fractional coordinates of each site, parallel to species',
    forces Array(Array(Float64)) COMMENT 'Force on each site, eV/angstrom (empty arrays where the dump has none)',
    magmoms Array(Float64) COMMENT 'Magnetic moment on each site, Bohr magnetons (0 where the dump has none)',
    occupancies Array(Float64) COMMENT 'Occupancy of each site; 1 almost everywhere',
    stress Array(Array(Float64)) COMMENT 'Stress tensor of the structure, kbar',
    energy Float64 COMMENT 'Total DFT energy of the cell, eV',
    energy_per_atom Float64 COMMENT 'Energy per atom, eV/atom',
    formation_energy Float64 COMMENT 'Formation energy (delta_e of the standard fit), eV/atom',
    stability Float64 COMMENT 'Distance from the convex hull as OQMD reports it, eV/atom; negative for hull phases (by how much they beat their competitors)',
    e_above_hull Float64 COMMENT 'greatest(stability, 0): the distance above the hull, 0 on it, as in the alexandria and gnome tables',
    band_gap Nullable(Float64) COMMENT 'Band gap from the calculation, eV',
    magnetization Nullable(Float64) COMMENT 'Total magnetic moment of the cell, Bohr magnetons',
    calculation_label LowCardinality(String) COMMENT 'Which calculation step: static (most), standard, relaxation, ...',
    converged Bool COMMENT 'Whether that calculation converged'
)
ENGINE = MergeTree
ORDER BY (entry_id, calculation_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
