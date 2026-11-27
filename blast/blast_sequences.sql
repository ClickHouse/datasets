-- The sequences of NCBI's BLAST databases - nt, nr and the rest - unpacked from their binary format:
-- one row per database entry (OID), i.e. per distinct sequence in that database. In nr and other
-- non-redundant databases one entry stands for every record with an identical sequence, so
-- `accessions`, `tax_ids` and `titles` are parallel arrays over all of them.
--
-- This is the BLAST search space as a table: what a BLAST search against `nr` searches, here
-- searchable with SQL. Sorted by database and volume, so one database is a contiguous range.
ATTACH TABLE datasets.blast_sequences UUID '3ae210ac-529a-56ec-a888-ab67396a176e'
(
    db LowCardinality(String) COMMENT 'BLAST database: nt, nr, swissprot, pdbaa, refseq_protein, 16S_ribosomal_RNA, ...',
    volume LowCardinality(String) COMMENT 'Volume of the database, e.g. nr.042',
    oid UInt32 COMMENT 'Ordinal id within the volume',
    molecule LowCardinality(String) COMMENT 'nucl or prot',
    accessions Array(String) COMMENT 'Every accession whose sequence this entry is',
    tax_ids Array(UInt32),
    titles Array(String),
    length UInt32,
    sequence_md5 FixedString(16) COMMENT 'MD5 of the sequence, joinable with the other sequence tables',
    sequence String CODEC(ZSTD(3))
)
ENGINE = MergeTree
ORDER BY (db, volume, oid)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
