-- How much distinct sequence does the archive really hold? Raw reads are counted in petabases,
-- but assembled, each run collapses to its unitigs - the sequence it actually contains once
-- coverage is removed. Per organism, reads deposited against what they assemble into.
SELECT
    r.organism,
    count() AS runs,
    formatReadableQuantity(sum(r.mbases) * 1e6) AS read_bases,
    formatReadableQuantity(sum(l.unitigs_total_length)) AS unitig_bases,
    round(sum(r.mbases) * 1e6 / sum(l.unitigs_total_length), 1) AS reads_per_assembled_base
FROM datasets.logan_assemblies AS l
INNER JOIN datasets.sra_runs AS r ON r.acc = l.accession
GROUP BY r.organism
ORDER BY sum(l.unitigs_total_length) DESC
LIMIT 1000;
