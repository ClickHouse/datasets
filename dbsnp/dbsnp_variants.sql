-- Every reference SNP (rs) in dbSNP, on both current human assemblies, from NCBI's VCF release.
--
-- One row per RS record per assembly, as dbSNP publishes it: multi-allelic records are not split,
-- so `alts` can have several alleles, and the per-allele fields (`freq`, the clinical ones) are
-- arrays aligned with [ref] + alts - element 1 is the reference allele. `chrom` is the chromosome
-- name for the primary assembly (1-22, X, Y, MT) and empty for alternate loci and patches, whose
-- RefSeq accession is in `contig`.
ATTACH TABLE datasets.dbsnp_variants UUID '224ea502-c8e2-577c-9c27-ada4d4a75c24'
(
    assembly LowCardinality(String) COMMENT 'GRCh38 or GRCh37',
    chrom LowCardinality(String) COMMENT '1-22, X, Y, MT; empty for alt loci and patches',
    pos UInt32 COMMENT '1-based VCF position',
    rs UInt64 COMMENT 'The rs number, without the rs: rs7412 is 7412',
    ref String,
    alts Array(String),
    contig LowCardinality(String) COMMENT 'RefSeq accession of the sequence, e.g. NC_000001.11',
    build_id Nullable(UInt16) COMMENT 'dbSNP build in which the RS was created',
    variant_class LowCardinality(String) COMMENT 'SNV, INDEL, DEL, INS, MNV, DIV ...',
    allele_origin UInt8 COMMENT 'SAO: 0 unspecified, 1 germline, 2 somatic, 3 both',
    suspect_reasons UInt32 COMMENT 'SSR bit field: 1 paralog, 2 byEST, 4 oldAlign, 8 Para_EST, 16 1kg failed, 1024 other',
    genes Array(Tuple(symbol String, gene_id UInt32)) COMMENT 'GENEINFO',
    pseudogenes Array(Tuple(symbol String, gene_id UInt32)),
    nonsynonymous_frameshift Bool, missense Bool, nonsense Bool, synonymous Bool,
    utr3 Bool, utr5 Bool, splice_acceptor Bool, splice_donor Bool, intron Bool,
    gene_region3 Bool, gene_region5 Bool,
    has_genotypes Bool COMMENT 'GNO', has_publication Bool COMMENT 'PM', published Bool COMMENT 'PUB',
    common Bool COMMENT 'A 1000 Genomes population has a minor allele of frequency >= 1%',
    freq Map(LowCardinality(String), Array(Nullable(Float64))) COMMENT 'Allele frequencies by study (1000Genomes, GnomAD, TOPMED, ALFA dbGaP_PopFreq, ...), ref first; NULL where the study did not see an allele',
    clinical_hgvs Array(String) COMMENT 'CLNHGVS, per allele',
    clinical_variant_ids Array(String) COMMENT 'CLNVI',
    clinical_origin Array(String) COMMENT 'CLNORIGIN',
    clinical_significance Array(String) COMMENT 'CLNSIG codes per allele: 0 uncertain, 2 benign, 3 likely benign, 4 likely pathogenic, 5 pathogenic, ...',
    clinical_disease_db Array(String) COMMENT 'CLNDISDB',
    clinical_disease_name Array(String) COMMENT 'CLNDN',
    clinical_review_status Array(String) COMMENT 'CLNREVSTAT',
    clinvar_accessions Array(String) COMMENT 'CLNACC: RCV accessions, |-separated within an allele'
)
ENGINE = MergeTree
ORDER BY (assembly, chrom, pos, rs)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
