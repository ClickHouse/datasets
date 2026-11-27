-- Every record of the GenBank release: the world's archive of publicly available nucleotide
-- sequences, parsed from the release flat files - 270 million records and 9.4 trillion bases in
-- release 274 (2026-10), with their annotation: organism and lineage, references, the feature
-- table (genes, coding sequences with their protein translations, RNAs, repeats, ...), links to
-- BioProject/BioSample/SRA, and the sequence itself.
--
-- One row per record (accession.version). The columns are shared with refseq (lib/bio/gbk.sh). CON
-- division records describe how a sequence is assembled from others (contig) and have no bases.
-- Sorted by division and organism, so one group of organisms is a narrow range and similar
-- sequences compress together; a single accession is found through the bloom filter.
--
-- ReplacingMergeTree on the whole sort key: a file that fails partway is simply loaded again, and
-- the rows it had already written collapse with their copies when parts merge. Until they have,
-- count() can exceed the number of records; uniqExact(accession) or FINAL gives the exact figure.
--
-- Not included: the WGS, TSA and TLS projects (6.7 billion more records, 56 trillion bases), which
-- GenBank distributes separately from the release, under genbank/wgs.
ATTACH TABLE datasets.genbank_records UUID '9ab30e4b-2ffe-52d3-8641-c665dcde72b9'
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
