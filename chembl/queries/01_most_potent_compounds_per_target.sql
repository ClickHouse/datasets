-- The most-studied human drug targets in ChEMBL, by the number of compounds with a measured IC50,
-- and the best potency reached against each.
SELECT
    t.pref_name AS target,
    uniqExact(a.molregno) AS compounds,
    count() AS ic50_measurements,
    min(toFloat64OrNull(a.standard_value)) AS best_ic50_nm
FROM datasets.chembl_activities AS a
INNER JOIN datasets.chembl_assays AS s ON s.assay_id = a.assay_id
INNER JOIN datasets.chembl_target_dictionary AS t ON t.tid = s.tid
WHERE a.standard_type = 'IC50' AND a.standard_units = 'nM' AND a.standard_relation = '='
  AND t.organism = 'Homo sapiens' AND t.target_type = 'SINGLE PROTEIN'
GROUP BY target
ORDER BY compounds DESC
LIMIT 1000;
