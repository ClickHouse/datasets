-- Which kinds of sequencing produce the best assemblies? Logan assembled every run the same way,
-- so the contig N50 is comparable across the whole archive. Joined with sra_runs for the assay and
-- platform: long reads assemble into far longer contigs than short reads; amplicon runs barely
-- assemble at all.
SELECT
    r.platform,
    r.assay_type,
    count() AS runs,
    round(median(l.contigs_n50)) AS median_contig_n50,
    round(quantile(0.9)(l.contigs_n50)) AS p90_contig_n50,
    formatReadableQuantity(sum(l.contigs_total_length)) AS assembled_bases
FROM datasets.logan_assemblies AS l
INNER JOIN datasets.sra_runs AS r ON r.acc = l.accession
WHERE l.contigs > 0
GROUP BY r.platform, r.assay_type
HAVING runs > 10000
ORDER BY median_contig_n50 DESC
LIMIT 1000;
