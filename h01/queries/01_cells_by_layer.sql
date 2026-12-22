-- The cells of the human cortex by layer: more glia than neurons, and oligodendrocytes thickest in the white matter.
SELECT cell_type, count() AS cells, countIf(layer = 'Layer 1') AS L1, countIf(layer = 'Layer 2') AS L2, countIf(layer = 'Layer 3') AS L3,
    countIf(layer = 'Layer 4') AS L4, countIf(layer = 'Layer 5') AS L5, countIf(layer = 'Layer 6') AS L6, countIf(layer = 'White matter') AS white_matter
FROM h01_somas
GROUP BY cell_type
ORDER BY cells DESC;
