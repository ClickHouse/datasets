-- Every genome assembly NCBI holds, from both of its archives, current and withdrawn.
--
-- GenBank (GCA_ accessions) is the archive: whatever a submitter deposited, warts and all, and
-- nobody else may change it. RefSeq (GCF_ accessions) is NCBI's curated derivative - a subset of
-- GenBank that passed quality screening, re-annotated by NCBI's own pipeline. The two are paired
-- through `paired_asm` when a GenBank assembly was taken up into RefSeq, which is why `source` is
-- part of the sort key rather than a filter column: asking for one archive should read one range.
--
-- `historical` rows are assemblies that were suppressed or replaced. They are the point of keeping
-- the historical files: a paper from 2015 cites an accession that is no longer current, and without
-- these rows the citation looks like a typo rather than a withdrawal. `asm_not_live_date` says when
-- it stopped being current and `excluded_from_refseq` usually says why.
--
-- Counts are the submitter's or the annotation pipeline's, not recomputed here. Where NCBI writes
-- 'na' the column is zero or empty rather than null, except the four measurements where zero would
-- be a claim: a genome of length zero, no GC, no genes.
ATTACH TABLE datasets.ncbi_assemblies UUID 'e2841149-d1cd-5e88-b7bc-132bb247fc92'
(
    assembly_accession String,              -- GCA_000001215.4 or GCF_000001215.4
    source LowCardinality(String),          -- 'genbank' or 'refseq'
    historical Bool,                        -- from the *_historical file: suppressed or replaced
    bioproject LowCardinality(String),
    biosample String,
    wgs_master String,
    refseq_category LowCardinality(String), -- 'reference genome', 'representative genome', 'na'
    taxid UInt32,
    species_taxid UInt32,
    organism_name String,
    infraspecific_name String,              -- strain=, breed=, cultivar=
    isolate String,
    version_status LowCardinality(String),  -- latest, replaced, suppressed
    assembly_level LowCardinality(String),  -- Complete Genome, Chromosome, Scaffold, Contig
    release_type LowCardinality(String),    -- Major, Minor, Patch
    genome_rep LowCardinality(String),      -- Full or Partial
    seq_rel_date Date32,
    asm_name String,
    asm_submitter String,
    gbrs_paired_asm String,                 -- the accession of the same assembly in the other archive
    paired_asm_comp LowCardinality(String), -- identical, different, na
    ftp_path String,
    excluded_from_refseq String,            -- the reasons RefSeq would not take it, semicolon-joined
    relation_to_type_material String,
    asm_not_live_date Date32,               -- when it stopped being current; epoch where still live
    assembly_type LowCardinality(String),   -- haploid, diploid, alternate-pseudohaplotype
    `group` LowCardinality(String),         -- invertebrate, bacteria, plant, vertebrate_mammalian...
    genome_size Nullable(UInt64),           -- bases; null where NCBI writes 'na'
    genome_size_ungapped Nullable(UInt64),
    gc_percent Nullable(Float32),
    replicon_count UInt32,
    scaffold_count UInt32,
    contig_count UInt32,
    annotation_provider String,
    annotation_name String,
    annotation_date Date32,
    total_gene_count Nullable(UInt32),      -- null where the assembly was never annotated
    protein_coding_gene_count Nullable(UInt32),
    non_coding_gene_count Nullable(UInt32),
    pubmed_id String,                       -- semicolon-joined; often several, often none
    retrieved_at DateTime
)
ENGINE = ReplacingMergeTree(retrieved_at)
ORDER BY (source, historical, species_taxid, assembly_accession)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
