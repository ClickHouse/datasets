-- How sure is ClinVar? Each variant's aggregate classification, by the strength of the evidence
-- behind it - the review status that ClinVar turns into its zero-to-four "gold stars". Most
-- classifications rest on a single submitter; "uncertain significance" is the largest single call.
SELECT
    multiIf(review_status = 'practice guideline', '4 stars',
            review_status = 'reviewed by expert panel', '3 stars',
            review_status = 'criteria provided, multiple submitters, no conflicts', '2 stars',
            review_status IN ('criteria provided, single submitter', 'criteria provided, conflicting classifications'), '1 star',
            '0 stars') AS stars,
    count() AS variants,
    round(countIf(clinical_significance IN ('Pathogenic', 'Likely pathogenic', 'Pathogenic/Likely pathogenic')) / variants * 100, 1) AS pct_pathogenic,
    round(countIf(clinical_significance = 'Uncertain significance') / variants * 100, 1) AS pct_uncertain,
    round(countIf(clinical_significance IN ('Benign', 'Likely benign', 'Benign/Likely benign')) / variants * 100, 1) AS pct_benign,
    round(countIf(clinical_significance LIKE 'Conflicting%') / variants * 100, 1) AS pct_conflicting
FROM datasets.clinvar_variants
WHERE assembly = 'GRCh38'
GROUP BY stars
ORDER BY stars DESC;
