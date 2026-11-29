-- A paragraph of English describing the crystal structure of every Materials Project material,
-- written by robocrystallographer (Ganose and Jain, 2019) from the structure itself: the space group,
-- the mineral prototype if it matches one, the coordination of every site, the polyhedra and how they
-- share corners, edges and faces, and the bond lengths. From the `robocrys` Delta table.
--
-- The source holds 1,000 materials twice, as identical documents written hours apart; the latest of
-- each is kept, so there is one row per material.
ATTACH TABLE datasets.materials_project_robocrys UUID '17c07671-6462-5532-9875-884e494c9715'
(
    material_id String COMMENT 'Materials Project id, alphabetical form',
    legacy_material_id String COMMENT 'Integer form, e.g. mp-149, where one exists',
    formula_pretty String,
    chemsys String,
    nsites UInt32,
    spacegroup_symbol LowCardinality(String),
    crystal_system LowCardinality(String),
    mineral LowCardinality(String) COMMENT 'Mineral or structure prototype the structure matches, e.g. Spinel, Heusler, (Cubic) Perovskite; empty if none',
    dimensionality UInt8 COMMENT 'Dimensionality of the bonded network: 0 (molecular) to 3',
    description String COMMENT 'The generated description',
    robocrys_version LowCardinality(String),
    deprecated Bool,
    last_updated DateTime64(6, 'UTC'),
    license LowCardinality(String) COMMENT 'BY-C (CC BY 4.0) or BY-NC (CC BY-NC 4.0, the GNoME materials)'
)
ENGINE = MergeTree
ORDER BY material_id
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
