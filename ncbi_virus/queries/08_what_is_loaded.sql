-- Which publication of NCBI Virus is loaded, and how many of the sequences arrived without
-- metadata because the FASTA was newer than the metadata file.
SELECT
    fasta_modified,
    metadata_modified,
    fasta_records,
    metadata_records,
    sequences,
    loaded_at
FROM datasets.ncbi_virus_snapshots FINAL
ORDER BY loaded_at DESC
LIMIT 1000;
