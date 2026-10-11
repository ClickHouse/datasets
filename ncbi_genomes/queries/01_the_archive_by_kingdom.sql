-- What is actually in the archive. GenBank only and current only, so nothing is counted twice:
-- RefSeq is a curated copy of a subset of these, and the historical rows are withdrawals.
-- Bacteria are the overwhelming majority, which is a fact about sequencing cost rather than
-- about life.
SELECT
    `group`,
    count() AS assemblies,
    countIf(assembly_level = 'Complete Genome') AS complete,
    round(100 * countIf(assembly_level = 'Complete Genome') / count(), 1) AS pct_complete,
    formatReadableQuantity(sum(genome_size)) AS total_bases,
    bar(count(), 0, 2000000, 40) AS chart
FROM ncbi_assemblies
WHERE source = 'genbank' AND NOT historical
GROUP BY `group` ORDER BY assemblies DESC;
