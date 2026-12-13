-- The stiffest compounds AFLOW has computed elastic constants for (AEL, Voigt-Reuss-Hill averages),
-- with Pugh's ratio of bulk to shear modulus: below about 1.75 a material tends to be brittle,
-- above it ductile.
SELECT
    compound,
    catalog,
    spacegroup_relax,
    round(ael_bulk_modulus_vrh) AS bulk_gpa,
    round(ael_shear_modulus_vrh) AS shear_gpa,
    round(ael_youngs_modulus_vrh) AS youngs_gpa,
    round(ael_bulk_modulus_vrh / ael_shear_modulus_vrh, 2) AS pugh_ratio,
    round(ael_debye_temperature) AS debye_k
FROM datasets.aflow_entries FINAL
WHERE ael_shear_modulus_vrh BETWEEN 1 AND 1200 AND ael_bulk_modulus_vrh BETWEEN 1 AND 1200
  AND ael_poisson_ratio BETWEEN -1 AND 0.5
ORDER BY ael_shear_modulus_vrh DESC
LIMIT 1000;
