-- The sequence of every polymer chain in the PDB, from wwPDB's pdb_seqres.txt: one row per chain
-- of every entry. Join to pdb_entries on pdb_id, and to the other sequence tables (UniProt,
-- GenBank, RefSeq) on sequence_md5.
ATTACH TABLE datasets.pdb_chains UUID '3a686872-15a4-571d-ad1a-5e9a48036609'
(
    pdb_id String COMMENT 'Upper case, as in pdb_entries',
    chain String COMMENT 'Chain id within the entry (case-sensitive)',
    molecule_type LowCardinality(String) COMMENT 'protein or na',
    length UInt32,
    description String COMMENT 'Molecule name',
    sequence_md5 FixedString(16),
    sequence String CODEC(ZSTD(3))
)
ENGINE = MergeTree
ORDER BY (pdb_id, chain)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
