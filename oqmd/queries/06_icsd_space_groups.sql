-- The symmetry of real and hypothetical crystals. Space groups of the ICSD structures OQMD has
-- calculated, against those from prototype decoration: real crystals pile into a few low-symmetry groups
-- (P2_1/c, C2/c, Pnma); prototype libraries are dominated by the high-symmetry structure types.
SELECT
    o.spacegroup AS spacegroup,
    any(g.hm) AS symbol,
    countIf(o.source = 'icsd') AS icsd,
    countIf(o.source = 'prototypes') AS prototypes,
    round(100 * icsd / sum(icsd) OVER (), 2) AS pct_of_icsd
FROM datasets.oqmd AS o
LEFT JOIN datasets.oqmd_spacegroups AS g ON g.number = o.spacegroup
WHERE NOT o.is_duplicate AND o.spacegroup > 0
GROUP BY spacegroup
ORDER BY icsd DESC
LIMIT 1000;
