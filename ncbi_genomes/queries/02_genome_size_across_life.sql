-- Genome size by domain, which spans five orders of magnitude. The median is the number to read:
-- a handful of lungfish and fern assemblies drag every mean upward, and the largest single genome
-- here is many times the human one.
--
-- `superkingdom` is a domain for cellular life and a *realm* for viruses, so the viral rows arrive
-- split across Riboviria, Duplodnaviria and the rest rather than gathered under one name. That is
-- the taxonomy's shape, not a bug - see the column comment in ncbi_taxonomy.sql.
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
