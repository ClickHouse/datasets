-- PBE makes crystals too big. PBEsol was designed to fix exactly that, and SCAN lands in between:
-- the volume per atom of each crystal under the three functionals, relative to PBE, by element family.
SELECT
    p.elements[1] AS first_element,
    count() AS crystals,
    round(median(ps.volume / ps.nsites) / median(p.volume / p.nsites), 4) AS pbesol_vs_pbe,
    round(median(s.volume / s.nsites) / median(p.volume / p.nsites), 4) AS scan_vs_pbe
FROM datasets.alexandria AS p
INNER JOIN datasets.alexandria AS s ON s.material_id = p.material_id AND s.functional = 'SCAN'
INNER JOIN datasets.alexandria AS ps ON ps.material_id = p.material_id AND ps.functional = 'PBEsol'
WHERE p.functional = 'PBE' AND p.dimensionality = 3
GROUP BY first_element
HAVING crystals >= 1000
ORDER BY pbesol_vs_pbe
LIMIT 1000;
