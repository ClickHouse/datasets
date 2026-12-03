-- The element table OQMD calculates with: atomic data, and the Herfindahl-Hirschman indices of production
-- (HHI_P) and reserves (HHI_R) used to judge supply risk.
--
-- A faithful copy of the `elements` table of the OQMD MySQL dump: the columns and types the dump's own CREATE
-- TABLE declares. License: CC BY 4.0 (oqmd.org/download). See oqmd/README.md for how the tables connect.
ATTACH TABLE datasets.oqmd_elements UUID 'b0aa3982-cb1d-5e33-86c6-0ccbf9a3ed4f'
(
    z Int32,
    name String,
    symbol String,
    `group` Int32,
    period Int32,
    mass Float64,
    density Float64,
    volume Float64,
    atomic_radii Int32,
    van_der_waals_radii Int32,
    covalent_radii Int32,
    melt Float64,
    boil Float64,
    specific_heat Float64,
    electronegativity Float64,
    first_ionization_energy Float64,
    s_elec Int32,
    p_elec Int32,
    d_elec Int32,
    f_elec Int32,
    production Float64,
    radioactive Int8,
    scattering_factors Nullable(String),
    HHI_P Nullable(Float32),
    HHI_R Nullable(Float32)
)
ENGINE = MergeTree
ORDER BY z
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
