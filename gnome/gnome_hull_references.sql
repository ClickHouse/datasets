-- The phases GNoME's convex hull was built against: the Materials Project and OQMD materials that compete
-- with GNoME's own (external_materials_summary.csv, 54,485 rows) and the Materials Project snapshot it
-- started from (mp_snapshot_summary.csv, 31,844 rows), recomputed with GNoME's settings.
--
-- Licence: CC BY-NC 4.0 (LICENSE-gnome.txt). Credit Google DeepMind; no commercial use.
ATTACH TABLE datasets.gnome_hull_references UUID 'c12744b1-35ad-5f0e-aa34-04cc24bc8df0'
(
    source LowCardinality(String) COMMENT 'external (Materials Project and OQMD phases on the hull) or mp_snapshot',
    material_id String COMMENT 'mp-NNN for Materials Project entries, a ten-hex-digit id otherwise',
    composition String COMMENT 'Cell composition, e.g. Ac1Ag2Ge2',
    formula String COMMENT 'Reduced formula',
    elements Array(LowCardinality(String)) COMMENT 'Distinct elements',
    nelements UInt8 COMMENT 'Number of distinct elements',
    nsites UInt32 COMMENT 'Atoms in the cell',
    energy Float64 COMMENT 'Total corrected energy of the cell, eV',
    energy_per_atom Float64 COMMENT 'energy / nsites, eV/atom',
    e_above_hull Float64 COMMENT 'Distance above the hull including GNoME (Decomposition Energy Per Atom All), eV/atom',
    e_above_hull_mp Float64 COMMENT 'Decomposition energy against the Materials Project hull alone, eV/atom'
)
ENGINE = MergeTree
ORDER BY (source, material_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
