-- Do GNoME's discoveries survive a better functional? For the materials recomputed with r2SCAN,
-- how often a material on the PBE hull is still on (or within 25 meV/atom of) the r2SCAN hull,
-- by how far below the Materials Project hull PBE put it.
SELECT
    multiIf(g.e_above_hull_mp < -0.1, 'more than 100 meV below MP', g.e_above_hull_mp < -0.025, '25-100 meV below MP',
            g.e_above_hull_mp < 0, '0-25 meV below MP', 'not below MP') AS pbe_novelty,
    count() AS materials,
    round(100 * countIf(r.e_above_hull = 0) / materials, 1) AS pct_on_r2scan_hull,
    round(100 * countIf(r.e_above_hull < 0.025) / materials, 1) AS pct_within_25_mev,
    round(corr(g.formation_energy, r.formation_energy), 4) AS formation_energy_correlation
FROM datasets.gnome AS g
INNER JOIN datasets.gnome_r2scan AS r USING (material_id)
WHERE g.e_above_hull = 0
GROUP BY pbe_novelty
ORDER BY pbe_novelty;
