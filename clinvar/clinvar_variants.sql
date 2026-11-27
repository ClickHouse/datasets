-- Every variant in ClinVar with its aggregate clinical classification, one row per variant per
-- genome assembly, from variant_summary.txt.
--
-- ClinVar is where clinical laboratories and researchers deposit their interpretations of human
-- genetic variants - pathogenic, benign, of uncertain significance - and the evidence level behind
-- them. This is the aggregate view: one classification per variant, reconciled from all
-- submissions (which are in clinvar_submissions). Each variant appears once for GRCh38 and once for
-- GRCh37, and a few thousand for NCBI36 or with no mapping ('na').
--
-- Positions are 1-based. position_vcf / ref_vcf / alt_vcf are the VCF-style left-aligned allele;
-- start / stop / reference_allele / alternate_allele are ClinVar's own, where indels are 'na'.
ATTACH TABLE datasets.clinvar_variants UUID '16058a2d-773d-5221-8958-377d884c19a8'
(
    assembly LowCardinality(String) COMMENT 'GRCh38, GRCh37, NCBI36 or na',
    chromosome LowCardinality(String) COMMENT '1-22, X, Y, MT, or Un',
    start UInt32,
    stop UInt32,
    allele_id UInt32 COMMENT 'ClinVar allele id',
    variation_id UInt32 COMMENT 'ClinVar variation id: https://www.ncbi.nlm.nih.gov/clinvar/variation/<id>/',
    type LowCardinality(String) COMMENT 'single nucleotide variant, Deletion, Duplication, Indel, copy number loss, ...',
    name String COMMENT 'HGVS-style name, e.g. NM_000546.6(TP53):c.743G>A (p.Arg248Gln)',
    gene_id Nullable(Int32) COMMENT 'NCBI Gene id; NULL where the variant spans none or many',
    gene_symbol String COMMENT 'Gene symbol(s), ;-separated when several',
    hgnc_id String,
    clinical_significance LowCardinality(String) COMMENT 'Aggregate germline classification, e.g. Pathogenic, Benign, Uncertain significance, Conflicting classifications of pathogenicity',
    clin_sig_simple Int8 COMMENT '1 = at least one pathogenic/likely pathogenic, 0 = none, -1 = no data',
    last_evaluated Nullable(Date32),
    rs_id Nullable(UInt64) COMMENT 'dbSNP rs number, without the rs',
    dbvar String COMMENT 'dbVar nsv/esv accessions',
    rcv_accessions Array(String) COMMENT 'RCV records: one per (variant, condition) pair',
    phenotype_ids String COMMENT 'MedGen, OMIM, MONDO, Orphanet, HPO ids of the conditions, |- and ,-separated',
    phenotypes Array(String) COMMENT 'Condition names',
    origin String COMMENT 'germline, somatic, de novo, maternal, ... as ;-separated list',
    origin_simple LowCardinality(String),
    chromosome_accession String COMMENT 'RefSeq accession of the chromosome, e.g. NC_000017.11',
    reference_allele String,
    alternate_allele String,
    cytogenetic String COMMENT 'Cytogenetic band, e.g. 17p13.1',
    review_status LowCardinality(String) COMMENT 'Evidence level, the basis of ClinVar''s star rating: practice guideline (4 stars), reviewed by expert panel (3), criteria provided multiple submitters no conflicts (2), ...',
    number_submitters UInt16,
    guidelines String,
    tested_in_gtr Bool COMMENT 'A test for the variant is registered in the Genetic Testing Registry',
    other_ids String COMMENT 'Ids in other databases (ClinGen, OMIM, UniProtKB, ...), comma-separated',
    submitter_categories UInt8 COMMENT '1 = submissions from clinical testing, 2 = research, 3 = both, 4 = none',
    position_vcf UInt32,
    ref_vcf String,
    alt_vcf String,
    somatic_clinical_impact String,
    somatic_clinical_impact_last_evaluated Nullable(Date32),
    review_status_clinical_impact LowCardinality(String),
    oncogenicity String,
    oncogenicity_last_evaluated Nullable(Date32),
    review_status_oncogenicity LowCardinality(String),
    scvs_germline Array(String) COMMENT 'Submissions (SCV) that contribute to the germline classification',
    scvs_somatic Array(String),
    scvs_oncogenicity Array(String)
)
ENGINE = MergeTree
ORDER BY (assembly, chromosome, start, allele_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
