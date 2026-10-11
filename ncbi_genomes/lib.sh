# NCBI's genome collection, from the bulk reports under
# https://ftp.ncbi.nlm.nih.gov/genomes/ASSEMBLY_REPORTS/ and the taxonomy dump under
# https://ftp.ncbi.nlm.nih.gov/pub/taxonomy/new_taxdump/.
#
# What this is not: the sequences. NCBI holds hundreds of terabytes of FASTA under genomes/all/,
# one directory per assembly, and nothing here touches it. These are the catalogue and the quality
# reports - what assemblies exist, who submitted them, how complete they are, whether they are
# contaminated, and whether they are filed under the right species. That is the part that answers
# questions across the whole archive rather than within one genome.
#
# NCBI asks that bulk users take the FTP/HTTPS mirrors rather than the E-utilities API, and that is
# what these are: eight static files, fetched once per run, totalling around 3.5 GB. Everything is
# public domain as a US government work; the submitters' own sequence records can carry their own
# terms, which is a question for genomes/all/ and not for this catalogue.
#
# Every file is tab-separated with one or two leading '#' comment lines, and writes the string 'na'
# for anything missing. 'na' has to become NULL rather than zero wherever zero would be a claim -
# a genome of length zero, an ANI of 0%, a completeness of 0% - so the casts below are deliberate
# and the four-line header strip is not optional.

NCBI_REPORTS="https://ftp.ncbi.nlm.nih.gov/genomes/ASSEMBLY_REPORTS"
NCBI_TAXONOMY="https://ftp.ncbi.nlm.nih.gov/pub/taxonomy/new_taxdump/new_taxdump.tar.gz"
# One connection. NCBI's terms ask for no more than three, and nothing here is slow enough to need
# them: the whole set is 3.5 GB of sequential reads from a CDN.
NCBI_CURL=(curl -sS --fail --location --retry 5 --retry-delay 10 --max-time 7200
           -A "ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets; milovidov@clickhouse.com)")

# ncbi_fetch <remote-name> <local-name> - download and strip the '#' header lines.
# The headers are documentation, not a column row: assembly_summary has two of them and the first
# is prose. Dropping every line that starts with '#' leaves pure TSV, which is the only form
# clickhouse-local can be given an explicit structure for.
ncbi_fetch() {
    local remote="$1" dest="$2" url
    case "$remote" in http*) url="$remote" ;; *) url="$NCBI_REPORTS/$remote" ;; esac
    log "fetching $remote"
    if [[ "$remote" == *.gz ]]; then
        "${NCBI_CURL[@]}" "$url" | zcat | grep -v '^#' > "$dest" || die "could not fetch $url"
    else
        "${NCBI_CURL[@]}" "$url" | grep -v '^#' > "$dest" || die "could not fetch $url"
    fi
    [ -s "$dest" ] || die "$url produced an empty $dest"
    log "$remote: $(wc -l < "$dest") rows, $(du -h "$dest" | cut -f1)"
}

# A TSV file read as all-String columns c1..cN. Casting in SQL rather than declaring types in the
# structure is what lets 'na' be told apart from an honest zero.
ncbi_strings() {
    local n="$1" i out=""
    for i in $(seq 1 "$n"); do out="$out${out:+, }c$i String"; done
    echo "$out"
}

# NCBI writes 'na' and '' for missing. These three turn both into NULL.
#   nn(x)  -> Nullable(String) that is NULL for 'na'
NCBI_NA="nullIf(nullIf(%s, 'na'), '')"
ncbi_nn()  { printf "nullIf(nullIf(%s, 'na'), '')" "$1"; }
ncbi_num() { printf "toFloat32OrNull(%s)" "$(ncbi_nn "$1")"; }
ncbi_int() { printf "toUInt64OrNull(%s)" "$(ncbi_nn "$1")"; }
# Counts where zero is a true answer: 'na' collapses to 0 on purpose.
ncbi_cnt() { printf "toUInt64OrZero(nullIf(%s, 'na'))" "$1"; }
# NCBI dates are ISO or 'na'. The epoch stands for "no date", as elsewhere in the collection.
ncbi_date() { printf "toDate32OrDefault(%s, toDate32('1970-01-01'))" "$(ncbi_nn "$1")"; }

# ---------------------------------------------------------------- assemblies

# ncbi_load_assemblies <table>
# Four files into one table: the two current archives and the two historical ones. They share a
# column layout, so `source` and `historical` are added here and the rest is one cast list.
ncbi_load_assemblies() {
    local t="$1" s f src hist
    s="$(create_staging "$t")"
    for f in genbank:0 refseq:0 genbank_historical:1 refseq_historical:1; do
        hist="${f##*:}"; f="${f%%:*}"; src="${f%%_*}"
        ncbi_fetch "assembly_summary_$f.txt" "$WORK_DIR/as.tsv"
        ch_insert_local "$s" "$(ncbi_assemblies_select "$WORK_DIR/as.tsv" "$src" "$hist")"
        rm -f "$WORK_DIR/as.tsv"
        log "assembly_summary_$f: $(ch_query "SELECT count() FROM \`$DB\`.\`$s\`") rows loaded so far"
    done
    replace_from_staging "$t" "$s"
}

ncbi_assemblies_select() {
    local file="$1" src="$2" hist="$3"
    cat <<SQL
SELECT
    c1 AS assembly_accession,
    '$src' AS source,
    $hist::Bool AS historical,
    c2 AS bioproject, c3 AS biosample, c4 AS wgs_master, c5 AS refseq_category,
    toUInt32OrZero(c6) AS taxid, toUInt32OrZero(c7) AS species_taxid,
    c8 AS organism_name, c9 AS infraspecific_name, c10 AS isolate,
    c11 AS version_status, c12 AS assembly_level, c13 AS release_type, c14 AS genome_rep,
    $(ncbi_date c15) AS seq_rel_date,
    c16 AS asm_name, c17 AS asm_submitter, c18 AS gbrs_paired_asm, c19 AS paired_asm_comp,
    c20 AS ftp_path, c21 AS excluded_from_refseq, c22 AS relation_to_type_material,
    $(ncbi_date c23) AS asm_not_live_date,
    c24 AS assembly_type, c25 AS \`group\`,
    $(ncbi_int c26) AS genome_size, $(ncbi_int c27) AS genome_size_ungapped,
    $(ncbi_num c28) AS gc_percent,
    $(ncbi_cnt c29) AS replicon_count, $(ncbi_cnt c30) AS scaffold_count, $(ncbi_cnt c31) AS contig_count,
    c32 AS annotation_provider, c33 AS annotation_name,
    $(ncbi_date c34) AS annotation_date,
    $(ncbi_int c35) AS total_gene_count, $(ncbi_int c36) AS protein_coding_gene_count,
    $(ncbi_int c37) AS non_coding_gene_count,
    c38 AS pubmed_id,
    now() AS retrieved_at
FROM file('$file', TabSeparated, '$(ncbi_strings 38)')
WHERE c1 != ''
SQL
}

# ---------------------------------------------------------------- prokaryote reports

ncbi_load_checkm() {
    local t="$1" s
    s="$(create_staging "$t")"
    ncbi_fetch CheckM_report_prokaryotes.txt "$WORK_DIR/checkm.tsv"
    ch_insert_local "$s" "
SELECT c1 AS genbank_accession, c2 AS refseq_accession,
       toUInt32OrZero(c3) AS taxid, toUInt32OrZero(c4) AS species_taxid,
       c5 AS organism_name, c6 AS species_name, c7 AS assembly_name,
       $(ncbi_num c8) AS completeness, $(ncbi_num c9) AS contamination,
       c10 AS marker_set, now() AS retrieved_at
FROM file('$WORK_DIR/checkm.tsv', TabSeparated, '$(ncbi_strings 10)')
WHERE c1 != ''"
    rm -f "$WORK_DIR/checkm.tsv"
    replace_from_staging "$t" "$s"
}

ncbi_load_ani() {
    local t="$1" s
    s="$(create_staging "$t")"
    ncbi_fetch ANI_report_prokaryotes.txt "$WORK_DIR/ani.tsv"
    ch_insert_local "$s" "
SELECT c1 AS genbank_accession, c2 AS refseq_accession,
       toUInt32OrZero(c3) AS taxid, toUInt32OrZero(c4) AS species_taxid,
       c5 AS organism_name, c6 AS species_name, c7 AS assembly_name,
       c8 AS assembly_type_category, c9 AS excluded_from_refseq,
       c10 AS declared_type_assembly, c11 AS declared_type_organism_name, c12 AS declared_type_category,
       $(ncbi_num c13) AS declared_type_ani, $(ncbi_num c14) AS declared_type_qcoverage,
       $(ncbi_num c15) AS declared_type_scoverage,
       c16 AS best_match_type_assembly, toUInt32OrZero(c17) AS best_match_species_taxid,
       c18 AS best_match_species_name, c19 AS best_match_type_category,
       $(ncbi_num c20) AS best_match_type_ani, $(ncbi_num c21) AS best_match_type_qcoverage,
       $(ncbi_num c22) AS best_match_type_scoverage,
       c23 AS best_match_status, c24 AS comment, c25 AS taxonomy_check_status,
       now() AS retrieved_at
FROM file('$WORK_DIR/ani.tsv', TabSeparated, '$(ncbi_strings 25)')
WHERE c1 != ''"
    rm -f "$WORK_DIR/ani.tsv"
    replace_from_staging "$t" "$s"
}

# The FCS run date is MM/DD/YYYY HH:MM:SS, the one non-ISO date in the set.
ncbi_load_fcs() {
    local t="$1" s src
    s="$(create_staging "$t")"
    for src in genbank refseq; do
        ncbi_fetch "fcs_summary_$src.txt.gz" "$WORK_DIR/fcs.tsv"
        ch_insert_local "$s" "
SELECT c1 AS assembly_accession, '$src' AS source,
       c2 AS fcs_gx_software_rev, c3 AS fcs_gx_db_rev,
       parseDateTimeOrZero(c4, '%m/%d/%Y %H:%i:%S') AS fcs_gx_run_date,
       c5 AS asserted_division, c6 AS top_inferred_division,
       $(ncbi_num c7) AS aggregate_coverage,
       $(ncbi_cnt c8) AS total_contaminant_accessions, $(ncbi_cnt c9) AS total_contaminant_length,
       $(ncbi_num c10) AS fraction_contaminated,
       $(ncbi_cnt c11) AS exclude_ct, $(ncbi_cnt c12) AS fix_ct, $(ncbi_cnt c13) AS trim_ct,
       $(ncbi_cnt c14) AS rare_ct, $(ncbi_cnt c15) AS review_ct, $(ncbi_cnt c16) AS info_ct,
       $(ncbi_cnt c17) AS adaptor_vector_ct, $(ncbi_cnt c18) AS organelle_ct,
       $(ncbi_cnt c19) AS primates, $(ncbi_cnt c20) AS anml_minus_primates, $(ncbi_cnt c21) AS fung,
       $(ncbi_cnt c22) AS plnt, $(ncbi_cnt c23) AS prst, $(ncbi_cnt c24) AS prok,
       $(ncbi_cnt c25) AS arch, $(ncbi_cnt c26) AS virs, $(ncbi_cnt c27) AS synt,
       $(ncbi_cnt c28) AS adaptor_vector,
       now() AS retrieved_at
FROM file('$WORK_DIR/fcs.tsv', TabSeparated, '$(ncbi_strings 28)')
WHERE c1 != ''"
        rm -f "$WORK_DIR/fcs.tsv"
    done
    replace_from_staging "$t" "$s"
}

ncbi_load_species_genome_size() {
    local t="$1" s
    s="$(create_staging "$t")"
    ncbi_fetch species_genome_size.txt "$WORK_DIR/sgs.tsv"
    ch_insert_local "$s" "
SELECT toUInt32OrZero(c1) AS species_taxid,
       $(ncbi_cnt c2) AS min_ungapped_length, $(ncbi_cnt c3) AS max_ungapped_length,
       $(ncbi_cnt c4) AS expected_ungapped_length, $(ncbi_cnt c5) AS number_of_genomes,
       c6 AS method, now() AS retrieved_at
FROM file('$WORK_DIR/sgs.tsv', TabSeparated, '$(ncbi_strings 6)')
WHERE c1 != ''"
    rm -f "$WORK_DIR/sgs.tsv"
    replace_from_staging "$t" "$s"
}

# ---------------------------------------------------------------- taxonomy

# The .dmp format is its own thing: fields are separated by the three characters tab-pipe-tab and
# every line ends with tab-pipe. Reading it as whole lines and splitting in SQL is simpler and
# safer than persuading a TSV parser that '|' is part of the delimiter.
ncbi_load_taxonomy() {
    local t="$1" s
    s="$(create_staging "$t")"
    log "fetching the taxonomy dump"
    "${NCBI_CURL[@]}" "$NCBI_TAXONOMY" -o "$WORK_DIR/taxdump.tar.gz" || die "could not fetch $NCBI_TAXONOMY"
    tar -xzf "$WORK_DIR/taxdump.tar.gz" -C "$WORK_DIR" rankedlineage.dmp nodes.dmp \
        || die "taxdump did not contain rankedlineage.dmp and nodes.dmp"
    rm -f "$WORK_DIR/taxdump.tar.gz"
    log "rankedlineage: $(wc -l < "$WORK_DIR/rankedlineage.dmp") taxa"
    # nodes.dmp gives rank and parent, rankedlineage gives the name and the eight flattened ranks.
    # The join is on taxid and every taxon appears in both, so an inner join would do; LEFT keeps a
    # taxon that one file has and the other does not rather than silently dropping it.
    ch_insert_local "$s" "
WITH
    nodes AS (
        SELECT toUInt32OrZero(f[1]) AS taxid, toUInt32OrZero(f[2]) AS parent_taxid, f[3] AS rank
        FROM (SELECT splitByString('\t|\t', line) AS f
              FROM file('$WORK_DIR/nodes.dmp', LineAsString, 'line String'))
        WHERE length(f) >= 3
    ),
    lineage AS (
        SELECT toUInt32OrZero(f[1]) AS taxid, f[2] AS name, f[3] AS species, f[4] AS genus,
               f[5] AS family, f[6] AS \`order\`, f[7] AS class, f[8] AS phylum, f[9] AS kingdom,
               replaceRegexpOne(f[10], '\t\\\\|\$', '') AS superkingdom
        FROM (SELECT splitByString('\t|\t', line) AS f
              FROM file('$WORK_DIR/rankedlineage.dmp', LineAsString, 'line String'))
        WHERE length(f) >= 10
    )
SELECT l.taxid, l.name, n.rank, n.parent_taxid,
       l.species, l.genus, l.family, l.\`order\`, l.class, l.phylum, l.kingdom, l.superkingdom,
       now() AS retrieved_at
FROM lineage l LEFT JOIN nodes n ON n.taxid = l.taxid
WHERE l.taxid != 0"
    rm -f "$WORK_DIR/rankedlineage.dmp" "$WORK_DIR/nodes.dmp"
    replace_from_staging "$t" "$s"
}
