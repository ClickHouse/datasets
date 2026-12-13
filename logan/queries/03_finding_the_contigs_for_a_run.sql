-- Every run's assembly is a public object in s3://logan-pub, so the table is also an index into
-- the assemblies. The largest single contigs assembled from metagenomes, with the URL of the
-- contig file to fetch - readable directly with ClickHouse's s3() and the FASTA-as-text formats.
SELECT
    l.accession,
    r.organism,
    l.contigs_max_length,
    l.contigs,
    formatReadableSize(l.contigs_zst_bytes) AS file_size,
    concat('https://logan-pub.s3.amazonaws.com/c/', l.accession, '/', l.accession, '.contigs.fa.zst') AS url
FROM datasets.logan_assemblies AS l
INNER JOIN datasets.sra_runs AS r ON r.acc = l.accession
WHERE r.organism LIKE '%metagenome%'
ORDER BY l.contigs_max_length DESC
LIMIT 1000;
