-- Every viral nucleotide sequence in GenBank and RefSeq, with its metadata, from NCBI Virus.
--
-- One row per sequence record (accession.version). The metadata comes from AllNuclMetadata.csv,
-- the sequence from AllNucleotide.fa; the two are published separately and refreshed on different
-- days, so a sequence newer than the metadata file has empty metadata columns, and a metadata row
-- whose sequence is not in the FASTA has an empty `sequence`. Both are rare and the monitor bounds
-- them.
--
-- Sorted by taxonomy so that near-identical genomes are stored next to each other: nine million
-- SARS-CoV-2 genomes compress 17-fold with plain ZSTD(3) in this order.
ATTACH TABLE datasets.ncbi_virus UUID '32d79e85-d61d-519b-8c0b-faf2c5983aa4'
(
    accession String COMMENT 'GenBank/RefSeq accession with version, e.g. MN908947.3; RefSeq ones start NC_/NG_/AC_',
    sequence_type LowCardinality(String) COMMENT 'GenBank or RefSeq',
    family LowCardinality(String) COMMENT 'ICTV family, e.g. Coronaviridae',
    genus LowCardinality(String),
    species LowCardinality(String) COMMENT 'ICTV binomial species name, e.g. Betacoronavirus pandemicum for SARS-CoV-2',
    molecule_type LowCardinality(String) COMMENT 'Baltimore-style genome type: ssRNA(+), dsDNA, ssRNA-RT, ...',
    completeness LowCardinality(String) COMMENT 'complete or partial, as NCBI Virus assesses it',
    length UInt32 COMMENT 'Sequence length in nucleotides (as stated by NCBI; the monitor checks it against the sequence)',
    strain String,
    isolate String,
    genotype String,
    segment String COMMENT 'Segment name or number, for segmented genomes such as influenza',
    host LowCardinality(String) COMMENT 'Host organism name, e.g. Homo sapiens',
    isolation_source String,
    geo_location String COMMENT 'As submitted: "Country: region"',
    country LowCardinality(String) COMMENT 'The part of geo_location before the colon',
    usa_state LowCardinality(String) COMMENT 'Two-letter state, for US samples where NCBI resolved one',
    collection_date_text String COMMENT 'Collection date as submitted: YYYY, YYYY-MM, YYYY-MM-DD, or a range such as 1971/1975',
    collection_date Nullable(Date32) COMMENT 'collection_date_text when it is a single full date, otherwise NULL',
    collection_year Nullable(UInt16) COMMENT 'Year of collection_date_text (the first year of a range)',
    release_date Nullable(Date32) COMMENT 'When the record was first made public',
    submitters String COMMENT 'Comma-separated author list of the submission',
    publications UInt16 COMMENT 'Number of publications NCBI Virus links to the record',
    sra_accessions Array(String) COMMENT 'SRA runs the sequence was assembled from, when submitted',
    biosample String,
    title String COMMENT 'The GenBank DEFINITION line',
    sequence String CODEC(ZSTD(3)) COMMENT 'The nucleotide sequence as deposited (IUPAC codes, upper case); empty if the FASTA did not have it',
    sequence_md5 FixedString(16) COMMENT 'MD5 of upper(sequence): identical genomes share it; hex() it to compare with RNAcentral/UniParc-style checksums'
)
ENGINE = MergeTree
ORDER BY (family, genus, species, accession)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
