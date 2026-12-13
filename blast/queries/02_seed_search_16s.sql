-- Identifying a bacterium from a fragment of its 16S rRNA gene, the way BLAST's first stage does:
-- overlapping 20-mers of the query, counted in every entry of the curated 16S database. The query is
-- 200 bases of Escherichia coli's 16S gene (bases 501-700 of NR_024570.1, around primer 515F).
WITH
    'ACTCCGTGCCAGCAGCCGCGGTAATACGGAGGGTGCAAGCGTTAATCGGAATTACTGGGCGTAAAGCGCACGCAGGCGGTTTGTTAAGTCAGATGTGAAATCCCCGGGCTCAACCTGGGAACTGCATCTGATACTGGCAAGCTTGAGTCTCGTAGAGGGGGGTAGAATTCCAGGTGTAGCGGTGAAATGCGTAGAGATCT' AS query,
    arrayMap(i -> substring(query, i, 20), range(1, length(query) - 18, 4)) AS seeds
SELECT
    accessions[1] AS accession,
    titles[1] AS title,
    arrayCount(s -> position(sequence, s) > 0, seeds) AS seed_hits,
    length(seeds) AS seeds_total
FROM datasets.blast_sequences
WHERE db = '16S_ribosomal_RNA'
ORDER BY seed_hits DESC
LIMIT 1000;
