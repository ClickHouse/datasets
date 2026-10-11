-- Genome size by kingdom, which spans five orders of magnitude. The median is the number to read:
-- a handful of lungfish and fern assemblies drag every mean upward, and the largest single genome
-- here is around forty times the human one.
SELECT
    t.superkingdom,
    count() AS assemblies,
    formatReadableQuantity(quantile(0.5)(a.genome_size)) AS median_bases,
    formatReadableQuantity(min(a.genome_size)) AS smallest,
    formatReadableQuantity(max(a.genome_size)) AS largest,
    round(avg(a.gc_percent), 1) AS avg_gc
FROM ncbi_assemblies a
JOIN ncbi_taxonomy t ON t.taxid = a.species_taxid
WHERE a.source = 'genbank' AND NOT a.historical AND a.genome_size IS NOT NULL
GROUP BY t.superkingdom ORDER BY assemblies DESC;
