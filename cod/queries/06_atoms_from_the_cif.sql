-- Reading the CIF itself: the shortest metal-oxygen bonds reported in the geometry tables.
-- `cif` is the whole file; this pulls the _geom_bond_ loop rows apart with a regular expression.
SELECT
    cod_id,
    formula_sum,
    concat(m[1], '-', m[2]) AS bond,
    toFloat64(m[3]) AS distance_angstrom
FROM datasets.cod_structures
ARRAY JOIN extractAllGroupsVertical(cif, '\n(Fe\\d*[A-Z]?|Cu\\d*[A-Z]?|Mn\\d*[A-Z]?)\\s+(O\\d+[A-Z]?)\\s+(?:\\S+\\s+)?(\\d\\.\\d+)\\(\\d+\\)') AS m
WHERE has(elements, 'O') AND hasAny(elements, ['Fe', 'Cu', 'Mn'])
  AND year >= 2020 AND position(cif, '_geom_bond_distance') > 0
ORDER BY distance_angstrom
LIMIT 1000;
