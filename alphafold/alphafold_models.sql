-- Every predicted structure in the AlphaFold Protein Structure Database, with its confidence.
--
-- One row per model (AF-<accession>-F1 for UniProt proteins, AF-<16 digits> for models of
-- sequences outside UniProt). Five providers publish into the database: GDM is Google DeepMind's
-- own 241 million predictions of UniProt; ATBC, BFVD, NTDX and VR3D are community sets (bacterial
-- genomes, viral proteins, Trypanosoma, virus structural proteins) added from 2026. The structures
-- themselves are mmCIF files at https://alphafold.ebi.ac.uk/files/<model id>-model_v6.cif.
--
-- mean_plddt is AlphaFold's own confidence, 0-100, averaged over residues: above 90 is very high,
-- 70-90 confident, 50-70 low, below 50 very low and often disordered. The three fraction_ columns
-- split the residues the same way (the very-low share is what is left over).
ATTACH TABLE datasets.alphafold_models UUID '0ec74f1b-d649-55cd-ae52-9eb35d7cfb74'
(
    model_id String COMMENT 'AlphaFold DB entry, e.g. AF-P04637-F1',
    uniprot_accession String COMMENT 'Empty for models of sequences outside UniProt',
    provider LowCardinality(String) COMMENT 'GDM (Google DeepMind), ATBC, BFVD, NTDX or VR3D',
    mean_plddt Float32 COMMENT 'Global pLDDT, the average per-residue confidence, 0-100',
    is_fragment Bool COMMENT 'The model covers part of a longer sequence',
    sequence_start UInt32,
    sequence_end UInt32,
    tax_id UInt32,
    organism LowCardinality(String),
    other_tax_ids Array(UInt32) COMMENT 'ATBC: further taxa the identical sequence occurs in',
    other_organisms Array(String),
    fraction_plddt_low Float32 COMMENT 'Share of residues with pLDDT 50-70',
    fraction_plddt_confident Float32 COMMENT 'Share with pLDDT 70-90',
    fraction_plddt_very_high Float32 COMMENT 'Share with pLDDT above 90',
    sequence String CODEC(ZSTD(3)) COMMENT 'The modelled amino-acid sequence'
)
ENGINE = MergeTree
ORDER BY (provider, tax_id, model_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
