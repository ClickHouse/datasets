-- JARVIS vacancy database: the energy it costs to remove one atom from a crystal, computed with DFT
-- for every symmetrically distinct site of 3D and 2D materials. One row per vacancy (material,
-- element, Wyckoff site).
ATTACH TABLE datasets.jarvis_vacancies UUID '169892f9-7b98-5ceb-8cef-89303c7139ee'
(
    id String COMMENT 'JVASP id, vacated element and Wyckoff letter, e.g. JVASP-867_Cu_a',
    jid String COMMENT 'The host material; joins jarvis_dft',
    bulk_formula String,
    element LowCardinality(String) COMMENT 'The element removed',
    wyckoff LowCardinality(String) COMMENT 'Wyckoff letter of the site',
    material_type LowCardinality(String) COMMENT '3D or 2D',
    formation_energy Float64 COMMENT 'Vacancy formation energy, eV',
    bulk_energy Float64 COMMENT 'Energy of the pristine supercell, eV',
    defective_energy Float64 COMMENT 'Energy of the supercell with the vacancy, eV',
    chemical_potential Float64 COMMENT 'Chemical potential of the removed element, eV',
    ff_vacancy Array(String) COMMENT 'The same vacancy computed with classical force fields (JARVIS-FF), where available',
    bulk_lattice_mat Array(Array(Float64)),
    bulk_coords Array(Array(Float64)),
    bulk_site_elements Array(LowCardinality(String)),
    defective_lattice_mat Array(Array(Float64)),
    defective_coords Array(Array(Float64)),
    defective_site_elements Array(LowCardinality(String))
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
