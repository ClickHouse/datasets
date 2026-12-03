-- Every protein in UniProtKB - Swiss-Prot (reviewed) and TrEMBL (unreviewed) - with its
-- annotation and sequence, parsed from the release flat files.
--
-- One row per UniProtKB entry. The scalar fields are typed columns; the structured parts of an
-- entry (cross-references to ~200 databases, sequence features, comment blocks) are arrays of
-- tuples, so that one entry stays one row and `ARRAY JOIN` opens whichever part a query needs.
-- `description`, `comments` and `citations` keep the source text for anything not extracted.
--
-- Sorted reviewed-first by taxon: Swiss-Prot (0.4% of rows) and any one organism are contiguous
-- ranges. Look up a single accession with WHERE accession = '...'; the bloom filter finds it.
ATTACH TABLE datasets.uniprot_proteins UUID '5ea18294-29b5-50e8-86ae-85ed72c224f4'
(
    accession String COMMENT 'Primary accession, e.g. P04637',
    entry_name String COMMENT 'Mnemonic entry name, e.g. P53_HUMAN',
    reviewed Bool COMMENT 'true for Swiss-Prot (manually reviewed), false for TrEMBL',
    secondary_accessions Array(String) COMMENT 'Accessions merged into this entry',
    length UInt32 COMMENT 'Sequence length, amino acids',
    mass_da UInt32 COMMENT 'Molecular mass of the sequence, daltons',
    crc64 String COMMENT 'UniProt''s CRC64 checksum of the sequence',
    sequence_md5 FixedString(16) COMMENT 'MD5 of the sequence, as UniParc and the other sequence tables here use',
    protein_name String COMMENT 'Recommended (Swiss-Prot) or submitted (TrEMBL) full name',
    description String COMMENT 'The whole DE block: alternative names, EC numbers, contained chains',
    ec_numbers Array(String),
    gene String COMMENT 'Primary gene name',
    gene_names Array(String) COMMENT 'All gene names, synonyms, ordered-locus and ORF names',
    organism LowCardinality(String),
    tax_id UInt32 COMMENT 'NCBI taxonomy id',
    lineage Array(LowCardinality(String)) COMMENT 'Taxonomic lineage, root first',
    organelle String COMMENT 'Where the gene is encoded when not in the nucleus/chromosome: Mitochondrion, Plastid, Plasmid ...',
    host_tax_ids Array(UInt32) COMMENT 'For viruses: taxa of the hosts',
    protein_existence UInt8 COMMENT '1 protein level, 2 transcript level, 3 homology, 4 predicted, 5 uncertain',
    keywords Array(LowCardinality(String)),
    created Date32 COMMENT 'When the entry entered UniProtKB',
    sequence_updated Date32,
    sequence_version UInt16,
    entry_updated Date32,
    entry_version UInt16,
    comment_topics Array(Tuple(topic LowCardinality(String), text String)) COMMENT 'The -!- blocks: FUNCTION, SUBCELLULAR LOCATION, DISEASE, CATALYTIC ACTIVITY, ...',
    comments String COMMENT 'The CC block as published, without the license footer',
    features Array(Tuple(type LowCardinality(String), location String, qualifiers String)) COMMENT 'FT lines: domains, sites, variants, modified residues, chains, ...',
    cross_references Array(Tuple(database LowCardinality(String), id String, extra Array(String))) COMMENT 'DR lines: EMBL, PDB, GO, Pfam, Ensembl, RefSeq, AlphaFoldDB, ...',
    pubmed_ids Array(UInt32) COMMENT 'PubMed ids of the cited references',
    citations String COMMENT 'The reference block as published: RN RP RC RX RG RA RT RL lines',
    sequence String CODEC(ZSTD(3)),
    INDEX accession_bf accession TYPE bloom_filter GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY (reviewed, tax_id, accession)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
