-- The codon usage of Escherichia coli K-12 MG1655 (U00096.3, the reference genome), computed from
-- the archive itself: every CDS feature, its coding sequence cut out of the record's bases by its
-- location, split into codons and counted. (Simple forward-strand locations only, "start..end".)
-- CTG, the leucine codon, comes first at about 50 per thousand, as in the published tables. The
-- CDSs are cut out inside arrayMap rather than with ARRAY JOIN features, which would copy the
-- record's 4.6 Mb sequence once per feature.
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
            arrayJoin(arrayMap(
                f -> substring(sequence, toUInt32(extract(f.location, '^([0-9]+)')),
                               toUInt32(extract(f.location, '\\.\\.([0-9]+)$')) - toUInt32(extract(f.location, '^([0-9]+)')) + 1),
                arrayFilter(f -> f.key = 'CDS' AND match(f.location, '^[0-9]+\\.\\.[0-9]+$'), features))) AS cds
        FROM datasets.genbank_records
        WHERE accession = 'U00096.3'
    )
    WHERE length(cds) % 3 = 0
)
WHERE match(codon, '^[ACGT]{3}$')
GROUP BY codon
ORDER BY n DESC;
