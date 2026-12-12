-- The quality of the prokaryotic archive, against the bar most papers use: completeness above 90%
-- and contamination below 5%. Grouped by the decade the assembly was released, because the answer
-- has changed a great deal and the old records are still there to be used by accident.
SELECT
    toStartOfInterval(a.seq_rel_date, INTERVAL 1 YEAR)::Date AS year,
    count() AS assemblies,
    round(100 * countIf(c.completeness >= 90 AND c.contamination < 5) / count(), 1) AS pct_passing,
    round(quantile(0.5)(c.completeness), 1) AS median_completeness,
    round(quantile(0.5)(c.contamination), 2) AS median_contamination
FROM ncbi_checkm c
JOIN ncbi_assemblies a ON a.assembly_accession = c.genbank_accession AND a.source = 'genbank'
WHERE c.completeness IS NOT NULL AND a.seq_rel_date > toDate32('2000-01-01')
GROUP BY year ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'pct_passing, median_completeness';
