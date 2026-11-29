-- JARVIS surface database (InterMat): DFT slabs of 3D materials cut along low-index planes, with the
-- surface energy, band edges and work function of each. One row per slab (material, Miller index,
-- thickness, functional).
ATTACH TABLE datasets.jarvis_surfaces UUID '1e7fa9a2-e712-5419-8338-dc6332de2f47'
(
    name String COMMENT 'e.g. Surface-JVASP-15348_miller_1_1_0_thickness_16_VASP_PBE_noDP',
    jid String COMMENT 'The bulk material; joins jarvis_dft',
    miller Array(Int8) COMMENT 'Miller index of the surface plane',
    thickness UInt16 COMMENT 'Slab thickness parameter, angstrom',
    method LowCardinality(String) COMMENT 'Code and functional, from the name: VASP_PBE_noDP (PBE, no dipole correction), VASP_R2SCAN, ...',
    formula String,
    surface_energy Float64 COMMENT 'J/m2',
    final_energy Float64 COMMENT 'Total energy of the slab, eV',
    efermi Float64 COMMENT 'Fermi level, eV',
    vacuum_level Float64 COMMENT 'Maximum of the planar-averaged electrostatic potential (avg_max), eV',
    work_function Float64 COMMENT 'vacuum_level - efermi, eV',
    scf_cbm Float64,
    scf_vbm Float64,
    surf_cbm Float64,
    surf_vbm Float64,
    potential_profile Array(Float64) COMMENT 'Planar-averaged electrostatic potential along the slab normal (phi), eV',
    lattice_mat Array(Array(Float64)) COMMENT 'Relaxed slab',
    coords Array(Array(Float64)),
    site_elements Array(LowCardinality(String)),
    cartesian Bool
)
ENGINE = MergeTree
ORDER BY name
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
