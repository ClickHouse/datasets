-- What is in AFLOW: entries by catalog, with how many have each kind of property. The ICSD catalog
-- is experimental structures recomputed; LIB1-LIB3 are every unary, binary and ternary decoration
-- of AFLOW's structure prototypes - mostly hypothetical, which is the point.
SELECT
    catalog,
    count() AS entries,
    uniqExact(arrayStringConcat(arraySort(species), '-')) AS chemical_systems,
    countIf(enthalpy_formation_atom < 0) AS negative_formation_enthalpy,
    countIf(egap > 0) AS with_band_gap,
    countIf(ael_bulk_modulus_vrh IS NOT NULL) AS with_elastic_constants,
    countIf(agl_thermal_conductivity_300K IS NOT NULL) AS with_thermal_conductivity
FROM datasets.aflow_entries FINAL
GROUP BY catalog
ORDER BY catalog;
