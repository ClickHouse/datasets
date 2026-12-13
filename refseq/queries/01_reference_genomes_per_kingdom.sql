-- How much reference genome sequence each branch of life has in RefSeq, and how much of it is
-- finished chromosomes (NC_) rather than contigs and scaffolds.
SELECT
    lineage[1] AS domain,
    lineage[2] AS kingdom_or_phylum,
    uniqExact(tax_id) AS organisms,
    count() AS records,
    formatReadableQuantity(sum(length)) AS bases,
    round(sumIf(length, startsWith(accession, 'NC_')) / sum(length) * 100, 1) AS pct_complete_chromosomes
FROM datasets.refseq_genomic
WHERE length > 0
GROUP BY domain, kingdom_or_phylum
ORDER BY sum(length) DESC
LIMIT 1000;
