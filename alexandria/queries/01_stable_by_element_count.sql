-- How many crystals are stable, by number of elements. Of every composition Alexandria has relaxed
-- with PBE, the share on the convex hull (no combination of other phases is lower in energy) and the
-- share within 25 meV/atom of it. Binaries are mostly explored; the frontier is quaternaries and up.
SELECT
    nelements,
    count() AS entries,
    countIf(e_above_hull = 0) AS on_hull,
    countIf(e_above_hull < 0.025) AS within_25_mev,
    round(100 * on_hull / entries, 2) AS pct_on_hull
FROM datasets.alexandria
WHERE functional = 'PBE' AND dimensionality = 3
GROUP BY nelements
ORDER BY nelements;
