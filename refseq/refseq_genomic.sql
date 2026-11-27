-- RefSeq's genomic records: chromosomes, plasmids, organelles, scaffolds and contigs of every
-- organism with a RefSeq genome (NC_, NW_, NZ_, NT_, AC_, NG_ ...), 64.9 M records and 6.7 trillion
-- bases in release 238, with their full annotation; plus the WGS master records (NZ_..00000000).
--
-- One row per record (accession.version), parsed from the release's GenBank-format flat files by
-- lib/bio/gbk2tsv and lib/bio/gbk.sh; the columns are the same as genbank_records'.
-- ReplacingMergeTree on the whole sort key, so a file reloaded after a failure collapses with its
-- first attempt; until merges have run, count() may exceed the record count (uniqExact(accession)
-- or FINAL give it exactly).
ATTACH TABLE datasets.refseq_genomic UUID 'fb7c34a6-355a-5e65-9d95-ff035ca7d2c6'
(
    accession String COMMENT 'Accession with version, e.g. MN908947.3 (protein records: e.g. NP_000537.3)',
    primary_accession String COMMENT 'Accession without version',
    secondary_accessions Array(String) COMMENT 'Older accessions merged into this record',
    locus String COMMENT 'LOCUS name',
    length UInt64 COMMENT 'Sequence length in bp or aa, as stated on the LOCUS line',
    molecule_type LowCardinality(String) COMMENT 'DNA, RNA, mRNA, rRNA, ss-RNA, ...; empty for proteins',
    topology LowCardinality(String) COMMENT 'linear or circular',
    division LowCardinality(String) COMMENT 'GenBank division: BCT, VRL, PLN, INV, PRI, ROD, MAM, VRT, PHG, ENV, PAT, EST, GSS, HTG, TSA, CON, SYN, UNA, STS; RefSeq: e.g. BCT, PLN',
    modified Date32 COMMENT 'Date on the LOCUS line: the last modification',
    definition String,
    dblink Array(Tuple(database String, ids Array(String))) COMMENT 'BioProject, BioSample, Sequence Read Archive, Assembly links',
    keywords Array(String),
    source String COMMENT 'SOURCE line: the common name of the organism',
    organism LowCardinality(String) COMMENT 'Scientific name of the organism',
    lineage Array(LowCardinality(String)) COMMENT 'Taxonomic lineage, root first',
    tax_id UInt32 COMMENT 'From the source feature''s /db_xref="taxon:..."',
    references Array(Tuple(number UInt16, bases String, authors String, consortium String, title String, journal String, pubmed UInt32, remark String)),
    comment String,
    features Array(Tuple(key LowCardinality(String), location String, qualifiers Array(Tuple(name LowCardinality(String), value String)))) COMMENT 'The feature table: source, gene, CDS, mRNA, ... with their /qualifiers; /translation holds the protein of a CDS',
    contig String COMMENT 'For CON records: how the sequence is assembled from other records, join(...)',
    dbsource String COMMENT 'For protein records: the nucleotide record the protein comes from',
    sequence_md5 FixedString(16) COMMENT 'MD5 of the upper-cased sequence',
    sequence String CODEC(ZSTD(3)) COMMENT 'The sequence, upper case; empty for CON records',
    INDEX accession_bf accession TYPE bloom_filter GRANULARITY 1
)
ENGINE = ReplacingMergeTree
ORDER BY (division, organism, accession)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
