-- Assembly statistics for every run of the Sequence Read Archive, from Logan.
--
-- Logan (Chikhi et al., Institut Pasteur, 2024) assembled every public SRA run as of its freeze -
-- 27 million accessions, 50 petabases of reads in v1.1; 38 million in v1.2 - into unitigs and
-- contigs, on AWS, in a month. The assemblies themselves are in s3://logan-pub (petabytes); this
-- is the per-run summary: how many sequences each assembly has, their total length, N50 and
-- longest, and how big the result is.
--
-- Joins to sra_runs on accession = acc for the organism, study and instrument. Logan also
-- publishes a run-to-taxid file (stats/sra_taxid.csv.zst); it is not loaded, because it maps an
-- organism *name* to every taxid with that name - 91 M rows for 37 M runs, Bacillus the bacterium
-- and Bacillus the stick insect side by side - and picking one would be inventing data.
ATTACH TABLE datasets.logan_assemblies UUID 'dd423608-dd44-505e-aaf7-0563863cffb5'
(
    accession String COMMENT 'SRA run accession (SRR/ERR/DRR)',
    processed_at Nullable(DateTime) COMMENT 'When Logan assembled the run',
    contigs_n50 Nullable(UInt64) COMMENT 'N50 of the contigs, bases',
    contigs Nullable(UInt64) COMMENT 'Number of contigs; NULL when Logan recorded none (an empty or failed assembly)',
    contigs_max_length Nullable(UInt64),
    contigs_total_length Nullable(UInt64) COMMENT 'Sum of contig lengths, bases',
    contigs_zst_bytes Nullable(UInt64) COMMENT 'Size of the compressed contig FASTA in s3://logan-pub/c/',
    unitigs_n50 Nullable(UInt64),
    unitigs Nullable(UInt64),
    unitigs_max_length Nullable(UInt64),
    unitigs_total_length Nullable(UInt64),
    unitigs_zst_bytes Nullable(UInt64) COMMENT 'Size of the compressed unitig FASTA in s3://logan-pub/u/',
    unitigs_raw_bytes Nullable(UInt64) COMMENT 'Size of the unitig FASTA before compression'
)
ENGINE = MergeTree
ORDER BY accession
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
