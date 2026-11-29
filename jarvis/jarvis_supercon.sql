-- JARVIS-SuperconDB: conventional (BCS) superconductors predicted from first principles. For about
-- 1,200 materials NIST computed the electron-phonon coupling with density-functional perturbation
-- theory and the transition temperature from the McMillan-Allen-Dynes formula. One row per material
-- and dataset: supercon_3d (bulk, 1,058) or supercon_2d (monolayers, 161).
ATTACH TABLE datasets.jarvis_supercon UUID 'b5e5d6ad-8278-5831-a147-19a079133a58'
(
    dataset LowCardinality(String) COMMENT 'supercon_3d or supercon_2d',
    jid String COMMENT 'JARVIS-DFT id; joins jarvis_dft',
    formula String COMMENT 'supercon_2d only; for supercon_3d join jarvis_dft on jid',
    elements Array(LowCardinality(String)),
    spg_number Nullable(UInt16) COMMENT 'supercon_2d only',
    formation_energy_peratom Nullable(Float64) COMMENT 'eV/atom, supercon_2d only',
    tc Float64 COMMENT 'Superconducting transition temperature, K (McMillan-Allen-Dynes)',
    lambda Float64 COMMENT 'Electron-phonon coupling constant',
    wlog Float64 COMMENT 'Logarithmic average phonon frequency, K',
    stability LowCardinality(String) COMMENT 'Dynamical stability: stable or unstable (imaginary phonon modes)',
    pressure LowCardinality(String) COMMENT 'e.g. 0 GPa',
    a2f Array(Float64) COMMENT 'Eliashberg spectral function alpha^2F(omega), interpolated',
    a2f_original_x Array(Float64) COMMENT 'Frequency grid of alpha^2F as computed (before interpolation)',
    a2f_original_y Array(Float64),
    lattice_mat Array(Array(Float64)),
    coords Array(Array(Float64)),
    site_elements Array(LowCardinality(String)),
    cartesian Bool
)
ENGINE = MergeTree
ORDER BY (dataset, jid)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
