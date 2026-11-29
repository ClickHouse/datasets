-- Heat sinks and thermal barriers: the extremes of lattice thermal conductivity at 300 K among
-- experimentally known compounds, from AFLOW's quasi-harmonic Debye model (AGL). Light, stiff,
-- simple crystals conduct; heavy, soft, complex ones insulate.
(
    SELECT 'highest' AS end, compound, spacegroup_relax, natoms,
           round(agl_thermal_conductivity_300K, 1) AS kappa_w_mk, round(agl_debye) AS debye_k,
           round(ael_bulk_modulus_vrh) AS bulk_gpa
    FROM datasets.aflow_entries FINAL
    WHERE catalog = 'ICSD' AND agl_thermal_conductivity_300K > 0
    ORDER BY agl_thermal_conductivity_300K DESC
    LIMIT 10
)
UNION ALL
(
    SELECT 'lowest' AS end, compound, spacegroup_relax, natoms,
           round(agl_thermal_conductivity_300K, 3) AS kappa_w_mk, round(agl_debye) AS debye_k,
           round(ael_bulk_modulus_vrh) AS bulk_gpa
    FROM datasets.aflow_entries FINAL
    WHERE catalog = 'ICSD' AND agl_thermal_conductivity_300K > 0 AND ael_bulk_modulus_vrh > 0
    ORDER BY agl_thermal_conductivity_300K
    LIMIT 10
);
