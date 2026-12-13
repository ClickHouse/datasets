-- When laboratories disagree. For every pair of submitters who classified the same variants, how
-- often one called a variant pathogenic or likely pathogenic while the other called it benign or
-- likely benign - a clinically meaningful disagreement, not a difference of one step.
WITH calls AS
(
    SELECT
        variation_id,
        submitter,
        multiIf(clinical_significance IN ('Pathogenic', 'Likely pathogenic'), 'P',
                clinical_significance IN ('Benign', 'Likely benign'), 'B', 'other') AS call
    FROM datasets.clinvar_submissions
    WHERE collection_method = 'clinical testing'
)
SELECT
    a.submitter AS lab_a,
    b.submitter AS lab_b,
    count() AS shared_variants,
    countIf(a.call != 'other' AND b.call != 'other' AND a.call != b.call) AS opposite_calls,
    round(opposite_calls / shared_variants * 100, 2) AS pct_opposite
FROM calls AS a
INNER JOIN calls AS b ON a.variation_id = b.variation_id
WHERE a.submitter < b.submitter
GROUP BY lab_a, lab_b
HAVING shared_variants > 10000
ORDER BY opposite_calls DESC
LIMIT 1000;
