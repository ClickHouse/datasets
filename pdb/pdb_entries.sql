-- Every entry in the Protein Data Bank: the experimentally determined 3D structures of proteins,
-- nucleic acids and their complexes, from wwPDB's entry index. One row per PDB entry.
ATTACH TABLE datasets.pdb_entries UUID '13733879-7da6-5786-9a68-1b7a2b9fdb5b'
(
    pdb_id String COMMENT 'Four-character PDB id, upper case, e.g. 1TUP',
    header LowCardinality(String) COMMENT 'Classification, e.g. HYDROLASE, TRANSFERASE, DNA BINDING PROTEIN',
    deposited Date32 COMMENT 'Accession (deposition) date',
    compound String COMMENT 'What the structure is of',
    source String COMMENT 'Source organism(s)',
    authors Array(String),
    resolution Nullable(Float32) COMMENT 'Resolution in angstrom; NULL for NMR and other methods without one',
    method LowCardinality(String) COMMENT 'X-RAY DIFFRACTION, ELECTRON MICROSCOPY, SOLUTION NMR, ...',
    entry_type LowCardinality(String) COMMENT 'prot, nuc or prot-nuc',
    method_class LowCardinality(String) COMMENT 'diffraction, EM, NMR or other'
)
ENGINE = MergeTree
ORDER BY pdb_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
