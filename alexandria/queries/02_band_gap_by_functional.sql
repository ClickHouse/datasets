-- The band-gap problem, crystal by crystal: the same structures relaxed with PBE, PBEsol and SCAN.
-- Semilocal DFT is known to underestimate gaps; the meta-GGA SCAN opens them up. Grouped by the size
-- of the PBE gap, the median SCAN/PBE ratio shows how much.
SELECT
    multiIf(p.band_gap < 0.5, '0-0.5 eV', p.band_gap < 1.5, '0.5-1.5 eV', p.band_gap < 3, '1.5-3 eV', '3+ eV') AS pbe_gap,
    count() AS crystals,
    round(median(p.band_gap), 3) AS median_pbe,
    round(median(ps.band_gap), 3) AS median_pbesol,
    round(median(s.band_gap), 3) AS median_scan,
    round(median(s.band_gap / p.band_gap), 3) AS median_scan_over_pbe
FROM datasets.alexandria AS p
INNER JOIN datasets.alexandria AS s ON s.material_id = p.material_id AND s.functional = 'SCAN'
INNER JOIN datasets.alexandria AS ps ON ps.material_id = p.material_id AND ps.functional = 'PBEsol'
WHERE p.functional = 'PBE' AND p.dimensionality = 3 AND p.band_gap > 0.1
GROUP BY pbe_gap
ORDER BY pbe_gap;
