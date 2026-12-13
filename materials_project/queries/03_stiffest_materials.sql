-- The stiffest crystals ever computed: Voigt-Reuss-Hill bulk and shear moduli from full elastic
-- tensors, for phases within 0.15 eV/atom of stability (diamond sits 0.11 above graphite in GGA).
-- Diamond and lonsdaleite lead, then cubic boron nitride's hexagonal cousin and the borides and
-- carbides. Fits that MP itself flags as unphysical or mechanically unstable are left out - some
-- report moduli of 10^13 GPa.
SELECT
    e.legacy_material_id AS mpid,
    e.formula_pretty,
    e.spacegroup_symbol,
    round(e.bulk_modulus_vrh) AS bulk_gpa,
    round(e.shear_modulus_vrh) AS shear_gpa,
    round(9 * e.bulk_modulus_vrh * e.shear_modulus_vrh / (3 * e.bulk_modulus_vrh + e.shear_modulus_vrh)) AS youngs_gpa,
    round(e.debye_temperature) AS debye_k,
    round(s.energy_above_hull, 3) AS e_above_hull
FROM datasets.materials_project_elasticity AS e
INNER JOIN datasets.materials_project_summary AS s USING (material_id)
WHERE e.state = 'successful' AND s.energy_above_hull < 0.15
  AND e.bulk_modulus_vrh BETWEEN 0 AND 1000 AND e.shear_modulus_vrh BETWEEN 0 AND 1000
  AND NOT arrayExists(w -> w LIKE '%negative eigenvalue%' OR w LIKE '%unphysical%', e.warnings)
ORDER BY e.shear_modulus_vrh DESC
LIMIT 1000;
