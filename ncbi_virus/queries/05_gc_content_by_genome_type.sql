-- GC content across the RefSeq reference genomes, one per virus species, by genome type. Computed
-- from the bases themselves: the share of G and C among A, C, G and T.
SELECT
    molecule_type,
    count() AS genomes,
    round(avg(gc) * 100, 1) AS mean_gc_pct,
    round(quantile(0.05)(gc) * 100, 1) AS p5,
    round(quantile(0.95)(gc) * 100, 1) AS p95,
    round(median(length)) AS median_length
FROM
(
    SELECT
        molecule_type,
        length,
        countSubstrings(sequence, 'G') + countSubstrings(sequence, 'C') AS gc_bases,
        gc_bases / greatest(1, gc_bases + countSubstrings(sequence, 'A') + countSubstrings(sequence, 'T')) AS gc
    FROM datasets.ncbi_virus
    WHERE sequence_type = 'RefSeq' AND completeness = 'complete'
)
GROUP BY molecule_type
ORDER BY genomes DESC;
