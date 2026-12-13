-- What is this sequence? A BLAST-style seed search in plain SQL.
--
-- The query is 300 nt of the mpox virus genome (bases 50,001-50,300 of NC_063383.1). It is cut
-- into overlapping 20-mers (seeds) every 5 bases; every reference genome is scored by how many
-- seeds it contains, and the best-scoring genomes are the answer. That is the first stage of BLAST
-- - exact seed hits - without the extension and statistics, and it is enough to tell mpox from
-- its close relatives vaccinia, cowpox and variola by how many seeds survive.
WITH
    'ACAATTCAGACTCCCACCAAATTAATGAATAAAGAAAATGCAGAAATGATTTTGGAAAAAATTGTTAATCATATAGCTATGTATATTAGTGACGAATCAATATATTCAGAAAATAATCCTGAATATATTGATTTTCGTAACAGATACGGAGACTATAGATCTCTCATTATAAAAAGTGATCACGAGTTTGTAAAGCTATGTAAAGATCATGCAGAGAAAAGTTCTCCAGAAACGCAACAAATGATTATCAAACACATATACGAACAATATCTTATTCCAGTATCTGAAGTACTATTAAAA' AS query,
    arrayMap(i -> substring(query, i, 20), range(1, length(query) - 18, 5)) AS seeds
SELECT
    accession,
    species,
    title,
    arrayCount(s -> position(sequence, s) > 0, seeds) AS seed_hits,
    length(seeds) AS seeds_total
FROM datasets.ncbi_virus
WHERE sequence_type = 'RefSeq'
ORDER BY seed_hits DESC
LIMIT 1000;
