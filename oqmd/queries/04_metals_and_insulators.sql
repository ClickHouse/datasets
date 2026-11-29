-- Metals, semiconductors and insulators among the stable materials. The band-gap distribution of the
-- hull phases by the anion they contain (or none). PBE underestimates gaps, so read the boundaries loosely.
SELECT
    multiIf(has(elements, 'F'), 'fluoride', has(elements, 'O'), 'oxide', has(elements, 'N'), 'nitride',
            has(elements, 'S') OR has(elements, 'Se') OR has(elements, 'Te'), 'chalcogenide',
            has(elements, 'Cl') OR has(elements, 'Br') OR has(elements, 'I'), 'halide', 'other') AS family,
    count() AS hull_phases,
    round(100 * countIf(band_gap = 0) / hull_phases, 1) AS pct_metallic,
    round(100 * countIf(band_gap > 0 AND band_gap < 3) / hull_phases, 1) AS pct_semiconductor,
    round(100 * countIf(band_gap >= 3) / hull_phases, 1) AS pct_insulator,
    round(median(band_gap), 2) AS median_gap
FROM datasets.oqmd
WHERE stability <= 0 AND NOT is_duplicate AND band_gap IS NOT NULL
GROUP BY family
ORDER BY hull_phases DESC;
