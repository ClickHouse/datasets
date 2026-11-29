-- JARVIS interface database (InterMat): DFT heterostructures of a film on a substrate, with the band
-- gap and band offset of each - the numbers that decide whether a semiconductor junction works. One
-- row per calculation: 593 of them for 439 interfaces (film, substrate, Miller indices, thicknesses,
-- displacement), because 154 interfaces were computed twice and are published twice under one name.
ATTACH TABLE datasets.jarvis_interfaces UUID '1345a28a-10fd-57f4-a473-175487c4bcce'
(
    name String COMMENT 'The source id, e.g. Interface-JVASP-1174_JVASP-105410_film_miller_0_0_1_sub_miller_0_0_1_...',
    record_index UInt32 COMMENT 'Position of the record in the source file, from 0; tells apart the two calculations sharing a name',
    film_jid String COMMENT 'The film material; joins jarvis_dft',
    substrate_jid String COMMENT 'The substrate material',
    film_miller Array(Int8),
    substrate_miller Array(Int8),
    final_energy Float64 COMMENT 'Total energy, eV',
    optb88vdw_bandgap Float64 COMMENT 'Band gap of the interface, eV; negative means overlapping bands',
    optb88vdw_cbm Float64,
    optb88vdw_vbm Float64,
    band_offset Nullable(Float64) COMMENT 'Band offset, eV, where the source gives a single number',
    offset_raw String COMMENT 'The offset field as published: a number, or an object of components',
    lattice_mat Array(Array(Float64)),
    coords Array(Array(Float64)),
    site_elements Array(LowCardinality(String)),
    cartesian Bool
)
ENGINE = MergeTree
ORDER BY (name, record_index)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
