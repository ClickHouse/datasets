# NCBI Pathogen Detection: isolates of ~110 bacterial and fungal pathogen groups, their metadata,
# AMRFinderPlus genotypes and SNP clusters, from https://ftp.ncbi.nlm.nih.gov/pathogen/Results/.
#
# Each group's directory has latest_snps/ pointing at its newest build (PDG<id>.<version>), with
#   AMR/<pdg>.amr.metadata.tsv                         isolates, 67 columns   -> pathogen_isolates
#   Clusters/<pdg>.reference_target.cluster_list.tsv   isolate -> SNP cluster -> pathogen_clusters
# Builds are produced continuously, some groups daily. Public domain (NCBI policy).
#
# Not loaded: Clusters/*.SNP_distances (pairwise SNP distances within clusters; 27 GB of Parquet
# for Salmonella alone), the SNP trees, and the .xml twins of the TSVs.

source "$REPO_ROOT/lib/bio/tools.sh"

PD_BASE="${PD_BASE:-https://ftp.ncbi.nlm.nih.gov/pathogen/Results}"
PD_HEADER=$'#label\tFDA_lab_id\tHHS_region\tIFSAC_category\tLibraryLayout\tPFGE_PrimaryEnzyme_pattern\tPFGE_SecondaryEnzyme_pattern\tPlatform\tRun\tasm_acc\tasm_level\tasm_stats_contig_n50\tasm_stats_length_bp\tasm_stats_n_contig\tassembly_method\tattribute_package\tbioproject_acc\tbioproject_center\tbiosample_acc\tisolate_identifiers\tcollected_by\tcollection_date\tepi_type\tfullasm_id\tgeo_loc_name\thost\thost_disease\tisolation_source\tlat_lon\tontological_term\toutbreak\tsample_name\tscientific_name\tserovar\tsource_type\tspecies_taxid\tsra_center\tsra_release_date\tstrain\tsequenced_by\tproject_name\tfood_origin\ttarget_acc\ttarget_creation_date\ttaxid\twgs_acc_prefix\twgs_master_acc\tminsame\tmindiff\tcomputed_types\tnumber_drugs_resistant\tnumber_drugs_intermediate\tnumber_drugs_susceptible\tnumber_drugs_tested\tnumber_amr_genes\tnumber_core_amr_genes\tAST_phenotypes\tAMR_genotypes\tAMR_genotypes_core\tnumber_stress_genes\tstress_genotypes\tnumber_virulence_genes\tvirulence_genotypes\tamrfinder_version\trefgene_db_version\tamrfinder_analysis_type\tamrfinder_applied'
PD_CLUSTER_HEADER=$'PDS_acc\ttarget_acc\tbiosample_acc\tgencoll_acc'

pd_curl() { curl -fsS -A "$BIO_UA" --retry 3 "$@"; }

# pd_groups -> organism group directory names
pd_groups() {
    pd_curl "$PD_BASE/" | grep -oE 'href="[A-Za-z0-9_.-]+/"' | cut -d'"' -f2 | tr -d / | grep -vxE 'pathogen|Results'
}

# pd_file <group> <subdir> <suffix> -> the file name in latest_snps/<subdir>/
pd_file() {
    # Some groups have no AMR or no Clusters directory; that is an empty answer, not an error -
    # under set -e a grep that matches nothing would otherwise end the whole run in silence.
    { pd_curl "$PD_BASE/$1/latest_snps/$2/" 2>/dev/null || true; } \
        | { grep -oE "PDG[0-9]+\.[0-9]+\.$3" || true; } | sort -u | head -1
}

# NULL -> '', and the two list shapes: "a,b,c" (one quoted list) and "k=v","k=w" (quoted items).
PD_N="if(%s = 'NULL', '', %s)"
pd_n() { printf "$PD_N" "$1" "$1"; }
pd_list()  { printf "if(%s IN ('NULL', ''), [], splitByChar(',', trim(BOTH '\"' FROM %s)))" "$1" "$1"; }
pd_items() { printf "if(%s IN ('NULL', ''), [], extractAll(%s, '\"([^\"]*)\"'))" "$1" "$1"; }
pd_u()     { printf "toUInt%s(%s)" "$2" "$1"; }

pd_isolates_select() {
    local g="$1" pdg="$2"
    cat <<EOF
SELECT
    '$g' AS organism_group, '$pdg' AS pdg,
    $(pd_n c43) AS target_acc, toDate32OrNull(c44) AS target_creation_date,
    $(pd_n c1) AS label, $(pd_n c19) AS biosample_acc, $(pd_n c17) AS bioproject_acc, $(pd_n c18) AS bioproject_center,
    $(pd_n c9) AS sra_run, $(pd_n c37) AS sra_center, toDate32OrNull(c38) AS sra_release_date,
    $(pd_n c10) AS asm_acc, $(pd_n c11) AS asm_level,
    toUInt32OrNull(c12) AS asm_contig_n50, toUInt32OrNull(c13) AS asm_length_bp, toUInt32OrNull(c14) AS asm_contigs,
    $(pd_n c15) AS assembly_method, $(pd_n c46) AS wgs_acc_prefix, $(pd_n c47) AS wgs_master_acc, $(pd_n c24) AS fullasm_id,
    $(pd_n c8) AS platform, $(pd_n c5) AS library_layout,
    $(pd_n c33) AS scientific_name, toUInt32OrNull(c45) AS taxid, toUInt32OrNull(c36) AS species_taxid,
    $(pd_n c39) AS strain, $(pd_n c34) AS serovar,
    $(pd_items c50) AS computed_types, $(pd_items c20) AS isolate_identifiers,
    $(pd_n c32) AS sample_name, $(pd_n c21) AS collected_by, $(pd_n c40) AS sequenced_by,
    $(pd_n c22) AS collection_date,
    toUInt16OrNull(extract(c22, '^([0-9]{4})')) AS collection_year,
    $(pd_n c25) AS geo_loc_name, trimBoth(splitByChar(':', $(pd_n c25))[1]) AS country, $(pd_n c29) AS lat_lon,
    $(pd_n c26) AS host, $(pd_n c27) AS host_disease, $(pd_n c28) AS isolation_source,
    $(pd_n c35) AS source_type, $(pd_n c23) AS epi_type, $(pd_n c16) AS attribute_package,
    $(pd_n c4) AS ifsac_category, $(pd_n c42) AS food_origin, $(pd_n c30) AS ontological_term,
    $(pd_n c31) AS outbreak, $(pd_n c41) AS project_name, $(pd_n c3) AS hhs_region, $(pd_n c2) AS fda_lab_id,
    $(pd_n c6) AS pfge_primary_pattern, $(pd_n c7) AS pfge_secondary_pattern,
    toUInt32OrNull(c48) AS min_same, toUInt32OrNull(c49) AS min_diff,
    toUInt16OrZero(c51) AS number_drugs_resistant, toUInt16OrZero(c52) AS number_drugs_intermediate,
    toUInt16OrZero(c53) AS number_drugs_susceptible, toUInt16OrZero(c54) AS number_drugs_tested,
    $(pd_list c57) AS ast_phenotypes,
    toUInt16OrZero(c55) AS number_amr_genes, toUInt16OrZero(c56) AS number_core_amr_genes,
    $(pd_list c58) AS amr_genotypes, $(pd_list c59) AS amr_genotypes_core,
    toUInt16OrZero(c60) AS number_stress_genes, $(pd_list c61) AS stress_genotypes,
    toUInt16OrZero(c62) AS number_virulence_genes, $(pd_list c63) AS virulence_genotypes,
    $(pd_n c64) AS amrfinder_version, $(pd_n c65) AS refgene_db_version, $(pd_n c66) AS amrfinder_analysis_type,
    c67 = '1' AS amrfinder_applied
FROM table
EOF
}

pd_structure() { local i s=""; for i in $(seq 1 "$1"); do s="$s${s:+, }c$i String"; done; echo "$s"; }

# pd_load_one <staging> <table> <group> <subdir> <suffix> <header> <ncols> <select fn> -> rows
pd_load_one() {
    local s="$1" t="$2" g="$3" sub="$4" suf="$5" header="$6" ncols="$7" sel="$8" f pdg url got n before
    f="$(pd_file "$g" "$sub" "$suf")"
    [ -n "$f" ] || { log "$g: no $sub file"; return 0; }
    pdg="${f%%.amr*}"; pdg="${pdg%%.reference_target*}"
    url="$PD_BASE/$g/latest_snps/$sub/$f"
    got="$(pd_curl -r 0-8191 "$url" | head -1 | tr -d '\r')" || true
    [ "$got" = "$header" ] || die "$g/$f: a new header; the positional read would misplace columns"
    n="$(pd_curl "$url" | tail -n +2 | grep -c .)" || n=0
    # Small groups can have a header and nothing else (Kosakonia_oryziphila's cluster list, for
    # one); an empty INSERT is an error, so record the zero and move on.
    if [ "$n" = 0 ]; then
        printf '%s\t%s\t%s\t%s\n' "$t" "$g" "$pdg" 0 >> "$WORK_DIR/snapshots.tsv"
        return 0
    fi
    before="$(table_rows "$s")"
    pd_curl "$url" | tail -n +2 \
        | ch_insert_local "$s" "$($sel "$g" "$pdg")" --input-format TSVRaw --structure "$(pd_structure "$ncols")" \
        || die "$g/$f: the load failed"
    [ "$(( $(table_rows "$s") - before ))" = "$n" ] || die "$g/$f: loaded $(( $(table_rows "$s") - before )) of $n rows"
    printf '%s\t%s\t%s\t%s\n' "$t" "$g" "$pdg" "$n" >> "$WORK_DIR/snapshots.tsv"
}

pd_clusters_select() {
    cat <<EOF
SELECT '$1' AS organism_group, '$2' AS pdg, c1 AS cluster, c2 AS target_acc, c3 AS biosample_acc, c4 AS gencoll_acc
FROM table
EOF
}

pd_run() {
    local groups g si sc n
    groups="$(pd_groups)"
    [ "$(grep -c . <<<"$groups")" -ge 80 ] || die "only $(grep -c . <<<"$groups") organism groups listed"
    : > "$WORK_DIR/snapshots.tsv"
    si="$(create_staging pathogen_isolates)"; sc="$(create_staging pathogen_clusters)"
    for g in $groups; do
        pd_load_one "$si" pathogen_isolates "$g" AMR 'amr\.metadata\.tsv' "$PD_HEADER" 67 pd_isolates_select
        pd_load_one "$sc" pathogen_clusters "$g" Clusters 'reference_target\.cluster_list\.tsv' "$PD_CLUSTER_HEADER" 4 pd_clusters_select
    done
    n="$(table_rows "$si")"
    [ "$n" -gt 1000000 ] || die "only $n isolates staged"
    replace_from_staging pathogen_isolates "$si"
    replace_from_staging pathogen_clusters "$sc"
    # ch, not ch_query: ch_query reads stdin from /dev/null.
    ch --query "INSERT INTO \`$DB\`.pathogen_snapshots SELECT c1, c2, c3, toUInt64(c4), now() FROM input('c1 String, c2 String, c3 String, c4 String') FORMAT TSV" \
        < "$WORK_DIR/snapshots.tsv"
    log "done: $n isolates, $(table_rows pathogen_clusters) clustered"
}
