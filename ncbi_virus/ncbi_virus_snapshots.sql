-- Which publication of the two NCBI Virus files each load came from.
--
-- Neither file carries a date in its name, so a snapshot is identified by the Last-Modified of
-- both. The weekly update compares them against this table and does nothing when both are
-- already loaded. The row is written after the swap; the table is replaced rather than appended,
-- so a crash in between costs a repeated download, never a double count.
ATTACH TABLE datasets.ncbi_virus_snapshots UUID '00dae58f-55f1-5c89-95d6-cf436b5f66b8'
(
    fasta_modified DateTime,
    metadata_modified DateTime,
    fasta_bytes UInt64 COMMENT 'Compressed size of AllNucleotide.fa.zst',
    fasta_records UInt64 COMMENT 'Sequences in the FASTA',
    metadata_records UInt64 COMMENT 'Rows in AllNuclMetadata.csv',
    sequences UInt64 COMMENT 'Rows loaded into ncbi_virus',
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (fasta_modified, metadata_modified)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
