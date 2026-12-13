-- The most strongly bound compounds in OQMD: hull phases with the most negative formation energy
-- per atom. Fluorides and oxides of the most electropositive metals take every place.
SELECT
    entry_id,
    composition,
    spacegroup,
    nsites,
    round(formation_energy, 3) AS formation_energy,
    round(band_gap, 2) AS band_gap,
    label
FROM datasets.oqmd
WHERE stability <= 0 AND NOT is_duplicate
ORDER BY formation_energy
LIMIT 1000;
