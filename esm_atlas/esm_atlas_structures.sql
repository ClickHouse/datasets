-- The ESM Metagenomic Atlas: a predicted structure for every protein in MGnify, the EBI's
-- catalogue of proteins found in environmental and microbiome sequencing - 774 million of them,
-- folded by Meta's ESMFold language model in 2022-23.
--
-- One row per MGnify protein (MGYP id). The structures are PDB files at
-- https://api.esmatlas.com/fetchPredictedStructure/<id>; this is their confidence. pLDDT is on a
-- 0-1 scale here (AlphaFold's is 0-100): above 0.7 is a confident fold, and the atlas calls a
-- structure "high quality" at pLDDT > 0.7 and pTM > 0.7.
ATTACH TABLE datasets.esm_atlas_structures UUID '7c41bcaa-78a6-5894-9ad5-95a5cda1c9ed'
(
    id String COMMENT 'MGnify protein id, MGYP + 12 digits',
    length UInt32 COMMENT 'Residues',
    plddt Float32 COMMENT 'Mean predicted lDDT, 0-1',
    ptm Float32 COMMENT 'Predicted TM-score of the whole fold, 0-1',
    num_conf UInt32 COMMENT 'Number of residues with pLDDT above 0.7',
    is_fragment Bool COMMENT 'MGnify marks the protein as a fragment (no start or no stop codon)',
    crc64 String COMMENT 'CRC64 checksum of the sequence, as UniProt computes it',
    esmfold_version LowCardinality(String),
    atlas_version LowCardinality(String) COMMENT 'v0 (2022-11) or v2023_02',
    sequence_dbs Array(LowCardinality(String)) COMMENT 'MGnify releases the sequence is in'
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
