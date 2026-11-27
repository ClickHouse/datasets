-- Every public run in the Sequence Read Archive, with its experiment, sample and study metadata.
--
-- One row per run (SRR/ERR/DRR). This is NCBI's own denormalised metadata table, the one it
-- publishes for Athena and BigQuery, rebuilt daily as Parquet in s3://sra-pub-metadata-us-east-1.
-- Column names are kept as NCBI has them, so queries written against the Athena table port over.
-- Only public runs are in it; suppressed and controlled-access objects are in sra_accessions.
ATTACH TABLE datasets.sra_runs UUID '780ab074-b08a-5920-a625-ece9584b822c'
(
    acc String COMMENT 'Run accession: SRR (NCBI), ERR (EBI) or DRR (DDBJ)',
    assay_type LowCardinality(String) COMMENT 'WGS, AMPLICON, RNA-Seq, WXS, ChIP-Seq, ...',
    center_name LowCardinality(String) COMMENT 'Submitting centre',
    consent LowCardinality(String) COMMENT 'public for every row here',
    experiment String COMMENT 'Experiment accession (SRX/ERX/DRX)',
    sample_name String,
    instrument LowCardinality(String) COMMENT 'Sequencer model, e.g. Illumina NovaSeq 6000',
    librarylayout LowCardinality(String) COMMENT 'SINGLE or PAIRED',
    libraryselection LowCardinality(String),
    librarysource LowCardinality(String) COMMENT 'GENOMIC, TRANSCRIPTOMIC, METAGENOMIC, VIRAL RNA, ...',
    platform LowCardinality(String) COMMENT 'ILLUMINA, OXFORD_NANOPORE, PACBIO_SMRT, ...',
    sample_acc String COMMENT 'SRA sample accession (SRS/ERS/DRS)',
    biosample String COMMENT 'BioSample accession (SAMN/SAMEA/SAMD)',
    organism LowCardinality(String) COMMENT 'Scientific name of the sequenced organism or metagenome',
    sra_study String COMMENT 'Study accession (SRP/ERP/DRP)',
    releasedate Nullable(Date32),
    bioproject String COMMENT 'BioProject accession (PRJNA/PRJEB/PRJDB)',
    mbytes Nullable(UInt32) COMMENT 'Size of the run in the archive, megabytes',
    loaddate Nullable(DateTime64(3, 'UTC')),
    avgspotlen Nullable(UInt32) COMMENT 'Average read (spot) length in bases',
    mbases Nullable(UInt32) COMMENT 'Bases in the run, millions',
    insertsize Nullable(UInt32),
    library_name String,
    biosamplemodel_sam Array(String) COMMENT 'BioSample package, e.g. Human, Microbe, Metagenome',
    collection_date_sam Array(String),
    geo_loc_name_country_calc LowCardinality(String) COMMENT 'Country NCBI resolved from the sample',
    geo_loc_name_country_continent_calc LowCardinality(String),
    geo_loc_name_sam Array(String),
    ena_first_public_run Array(String),
    ena_last_update_run Array(String),
    sample_name_sam Array(String),
    datastore_filetype Array(LowCardinality(String)) COMMENT 'Formats the run is stored in: sra, fastq, bam, ...',
    datastore_provider Array(LowCardinality(String)) COMMENT 'Where copies are: ncbi, s3, gs',
    datastore_region Array(LowCardinality(String)),
    attributes Map(String, String) COMMENT 'Every BioSample and run attribute, e.g. attributes[''host_sam'']',
    run_file_version Nullable(Int32)
)
ENGINE = MergeTree
ORDER BY (organism, sra_study, acc)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
