-- The codon usage of Escherichia coli, computed from the archive itself: every CDS feature of the
-- bacterial division's E. coli records, its coding sequence cut out of the record's bases by its
-- location, split into codons and counted. (Simple forward-strand locations only, "start..end".)
WITH 'Escherichia coli' AS org
SELECT
    codon,
    count() AS n,
    round(n / sum(n) OVER () * 1000, 2) AS per_thousand
FROM
(
    SELECT
        arrayJoin(arrayMap(i -> substring(cds, i, 3), range(1, length(cds) - 1, 3))) AS codon
    FROM
    (
        SELECT
            substring(sequence, toUInt32(extract(f.location, '^([0-9]+)')),
                      toUInt32(extract(f.location, '\\.\\.([0-9]+)$')) - toUInt32(extract(f.location, '^([0-9]+)')) + 1) AS cds
        FROM datasets.genbank_records
        ARRAY JOIN features AS f
        WHERE division = 'BCT' AND organism = org AND f.key = 'CDS' AND match(f.location, '^[0-9]+\\.\\.[0-9]+$')
    )
    WHERE length(cds) % 3 = 0
)
WHERE match(codon, '^[ACGT]{3}$')
GROUP BY codon
ORDER BY n DESC;
