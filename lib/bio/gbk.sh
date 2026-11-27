# GenBank flat-file records -> rows. Shared by genbank and refseq, whose files (GenBank release
# .seq, RefSeq .gbff nucleotide and .gpff protein) are all GenBank-format flat files.
#
# lib/bio/gbk2tsv groups each record's lines into one TSV row, one column per top-level keyword,
# unwrapping continuation lines (see the comment at the top of gbk2tsv.c); the SELECT below does the
# field-level parsing. Source after lib/bio/tools.sh.

GBK_KEYWORDS="LOCUS DEFINITION ACCESSION VERSION DBLINK KEYWORDS SOURCE REFERENCE COMMENT FEATURES CONTIG DBSOURCE"
GBK_STRUCTURE="r_locus String, r_definition String, r_accession String, r_version String, r_dblink String, r_keywords String, r_source String, r_reference String, r_comment String, r_features String, r_contig String, r_dbsource String, r_seq String"

# The columns every GenBank-format table here has, in this order (the SELECT's aliases match).
GBK_COLUMNS_SQL="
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
    tax_id UInt32 COMMENT 'From the source feature''s /db_xref=\"taxon:...\"',
    references Array(Tuple(number UInt16, bases String, authors String, consortium String, title String, journal String, pubmed UInt32, remark String)),
    comment String,
    features Array(Tuple(key LowCardinality(String), location String, qualifiers Array(Tuple(name LowCardinality(String), value String)))) COMMENT 'The feature table: source, gene, CDS, mRNA, ... with their /qualifiers; /translation holds the protein of a CDS',
    contig String COMMENT 'For CON records: how the sequence is assembled from other records, join(...)',
    dbsource String COMMENT 'For protein records: the nucleotide record the protein comes from',
    sequence_md5 FixedString(16) COMMENT 'MD5 of the upper-cased sequence',
    sequence String CODEC(ZSTD(3)) COMMENT 'The sequence, upper case; empty for CON records',
    INDEX accession_bf accession TYPE bloom_filter GRANULARITY 1"

# The SELECT, reading gbk2tsv's output from `table`. Quoted heredoc: everything below is SQL.
gbk_select() {
    cat <<'EOF'
WITH
    splitByWhitespace(r_locus) AS lt,
    arrayFilter(l -> l != '', splitByChar('\n', r_source)) AS src_lines,
    arrayFirstIndex(l -> startsWith(l, 'ORGANISM'), src_lines) AS org_i,
    arrayFilter(l -> l != '', splitByChar('\n', r_reference)) AS ref_lines,
    arraySplit((l, s) -> s, ref_lines, arrayMap(l -> match(l, '^[0-9]+( |$)'), ref_lines)) AS ref_blocks,
    arrayFilter(l -> l != '', splitByChar('\n', r_features)) AS feat_lines,
    arraySplit((l, s) -> s, feat_lines, arrayMap(l -> NOT startsWith(l, '/'), feat_lines)) AS feat_blocks
SELECT
    splitByWhitespace(r_version)[1] AS accession,
    splitByWhitespace(r_accession)[1] AS primary_accession,
    arraySlice(splitByWhitespace(r_accession), 2) AS secondary_accessions,
    lt[1] AS locus,
    toUInt64OrZero(lt[2]) AS length,
    if(lt[3] = 'bp' AND NOT has(['linear', 'circular'], lt[4]) AND length(lt) > 6, lt[4], '') AS molecule_type,
    if(has(lt, 'circular'), 'circular', if(has(lt, 'linear'), 'linear', '')) AS topology,
    lt[-2] AS division,
    toDate32(parseDateTimeBestEffortOrZero(lt[-1])) AS modified,
    replaceRegexpOne(r_definition, '\\.$', '') AS definition,
    arrayMap(l -> (trimBoth(splitByChar(':', l)[1]),
                   arrayMap(x -> trimBoth(x), splitByChar(',', trimBoth(substring(l, position(l, ':') + 1))))),
             arrayFilter(l -> position(l, ':') > 0, splitByChar('\n', r_dblink))) AS dblink,
    if(r_keywords IN ('', '.'), [], arrayMap(x -> trimBoth(x), splitByChar(';', replaceRegexpOne(r_keywords, '\\.$', '')))) AS keywords,
    src_lines[1] AS source,
    if(org_i > 0, trimBoth(substring(src_lines[org_i], 9)), '') AS organism,
    if(org_i > 0, arrayFilter(x -> x != '', arrayMap(x -> trimBoth(replaceRegexpOne(x, '\\.$', '')),
        splitByChar(';', arrayStringConcat(arraySlice(src_lines, org_i + 1), ' ')))), []) AS lineage,
    toUInt32OrZero(extract(r_features, '/db_xref="taxon:([0-9]+)"')) AS tax_id,
    arrayMap(b -> (
        toUInt16OrZero(extract(b[1], '^([0-9]+)')),
        trimBoth(extract(b[1], '^[0-9]+ +(.*)$')),
        trimBoth(substring(arrayFirst(l -> startsWith(l, 'AUTHORS'), b), 8)),
        trimBoth(substring(arrayFirst(l -> startsWith(l, 'CONSRTM'), b), 8)),
        trimBoth(substring(arrayFirst(l -> startsWith(l, 'TITLE'), b), 6)),
        trimBoth(substring(arrayFirst(l -> startsWith(l, 'JOURNAL'), b), 8)),
        toUInt32OrZero(trimBoth(substring(arrayFirst(l -> startsWith(l, 'PUBMED'), b), 7))),
        trimBoth(substring(arrayFirst(l -> startsWith(l, 'REMARK'), b), 7))), ref_blocks) AS references,
    r_comment AS comment,
    arrayMap(b -> (
        splitByChar(' ', b[1])[1],
        trimBoth(substring(b[1], position(b[1], ' ') + 1)),
        arrayMap(q -> (
            extract(q, '^/([^=]+)'),
            if(position(q, '=') > 0,
               replaceAll(trim(BOTH '"' FROM substring(q, position(q, '=') + 1)), '""', '"'),
               '')), arraySlice(b, 2))), feat_blocks) AS features,
    r_contig AS contig,
    r_dbsource AS dbsource,
    MD5(upper(r_seq)) AS sequence_md5,
    upper(r_seq) AS sequence
FROM table
EOF
}
