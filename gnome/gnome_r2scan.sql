-- GNoME's r2SCAN recalculations: 139,541 of its stable materials recomputed with the r2SCAN meta-GGA
-- functional, which predicts formation energies far better than PBE. One row per material; join to gnome
-- on material_id for the structure and the PBE numbers. From stable_materials_r2scan.csv, which dates from
-- 2023: 22,498 of its materials are no longer in the December 2024 summary, so an INNER JOIN drops them.
--
-- Licence: CC BY-NC 4.0 (LICENSE-gnome.txt). Credit Google DeepMind; no commercial use.
ATTACH TABLE datasets.gnome_r2scan UUID '639e3ad6-299c-5082-b50c-78464855e3e2'
(
    material_id String COMMENT 'GNoME id, as in gnome.material_id',
    composition String COMMENT 'Cell composition, e.g. Nd7Os1Pr3Si5',
    formula String COMMENT 'Reduced formula',
    elements Array(LowCardinality(String)) COMMENT 'Distinct elements',
    nelements UInt8 COMMENT 'Number of distinct elements',
    nsites UInt32 COMMENT 'Atoms in the cell',
    volume Float64 COMMENT 'Cell volume after the r2SCAN relaxation, cubic angstrom',
    density Float64 COMMENT 'Density, g/cm3',
    point_group LowCardinality(String) COMMENT 'Point group',
    spacegroup_symbol LowCardinality(String) COMMENT 'Space group symbol',
    spacegroup UInt16 COMMENT 'International space group number (1-230)',
    crystal_system LowCardinality(String) COMMENT 'Crystal system',
    energy Float64 COMMENT 'Total r2SCAN energy of the cell, corrected, eV',
    energy_per_atom Float64 COMMENT 'energy / nsites, eV/atom',
    formation_energy Float64 COMMENT 'r2SCAN formation energy, eV/atom',
    decomposition_energy Float64 COMMENT 'Energy relative to the r2SCAN hull of all other phases, eV/atom',
    e_above_hull Float64 COMMENT 'Distance above the r2SCAN convex hull of everything, eV/atom',
    e_above_hull_mp Float64 COMMENT 'Decomposition energy against the Materials Project phases, eV/atom',
    e_above_hull_mp_oqmd Float64 COMMENT 'Decomposition energy against Materials Project + OQMD, eV/atom'
)
ENGINE = MergeTree
ORDER BY material_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
