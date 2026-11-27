# ClinVar: human genetic variants and their clinical interpretations, from NCBI's tab-delimited
# reports at https://ftp.ncbi.nlm.nih.gov/pub/clinvar/tab_delimited/ (refreshed weekly).
#
#   variant_summary.txt.gz      ~460 MB, one row per variant per assembly
#   submission_summary.txt.gz   ~410 MB, one row per submitted interpretation
#
# Public domain (NCBI policy: no restrictions on use or redistribution; submitters' own claims
# aside). Both files are raw TSV - free text with backslashes in it - read positionally after the
# header line has been checked, because a name-matched read fills a renamed column with defaults.
# ClinVar writes '-' and 'na' for missing values and -1 for "no gene" / "no rs"; those become NULL
# or empty here, never a number.

source "$REPO_ROOT/lib/bio/tools.sh"

CV_BASE="${CV_BASE:-https://ftp.ncbi.nlm.nih.gov/pub/clinvar/tab_delimited}"

CV_VARIANT_HEADER=$'#AlleleID\tType\tName\tGeneID\tGeneSymbol\tHGNC_ID\tClinicalSignificance\tClinSigSimple\tLastEvaluated\tRS# (dbSNP)\tnsv/esv (dbVar)\tRCVaccession\tPhenotypeIDS\tPhenotypeList\tOrigin\tOriginSimple\tAssembly\tChromosomeAccession\tChromosome\tStart\tStop\tReferenceAllele\tAlternateAllele\tCytogenetic\tReviewStatus\tNumberSubmitters\tGuidelines\tTestedInGTR\tOtherIDs\tSubmitterCategories\tVariationID\tPositionVCF\tReferenceAlleleVCF\tAlternateAlleleVCF\tSomaticClinicalImpact\tSomaticClinicalImpactLastEvaluated\tReviewStatusClinicalImpact\tOncogenicity\tOncogenicityLastEvaluated\tReviewStatusOncogenicity\tSCVsForAggregateGermlineClassification\tSCVsForAggregateSomaticClinicalImpact\tSCVsForAggregateOncogenicityClassification'
CV_SUBMISSION_HEADER=$'#VariationID\tClinicalSignificance\tDateLastEvaluated\tDescription\tSubmittedPhenotypeInfo\tReportedPhenotypeInfo\tReviewStatus\tCollectionMethod\tOriginCounts\tSubmitter\tSCV\tSubmittedGeneSymbol\tExplanationOfInterpretation\tSomaticClinicalImpact\tOncogenicity\tContributesToAggregateClassification'

cv_structure() { # <n> -> "c1 String, ..., cn String"
    local i out=""; for i in $(seq 1 "$1"); do out="$out${out:+, }c$i String"; done; echo "$out"
}

# '-' / 'na' / '' -> NULL date; ClinVar writes 'Dec 17, 2024'
CV_DATE="toDate32(parseDateTimeBestEffortOrNull(nullIf(nullIf(%s, '-'), 'na')))"
cv_date() { printf "$CV_DATE" "$1"; }
cv_dash() { printf "if(%s IN ('-', 'na'), '', %s)" "$1" "$1"; }
cv_list() { printf "arrayFilter(x -> x NOT IN ('', '-', 'na'), splitByChar('|', %s))" "$1"; }

cv_variants_select() {
    cat <<EOF
SELECT
    c17 AS assembly, c19 AS chromosome,
    toUInt32OrZero(c20) AS start, toUInt32OrZero(c21) AS stop,
    toUInt32(c1) AS allele_id, toUInt32OrZero(c31) AS variation_id,
    c2 AS type, c3 AS name,
    if(toInt32OrZero(c4) > 0, toInt32(c4), NULL) AS gene_id,
    $(cv_dash c5) AS gene_symbol, $(cv_dash c6) AS hgnc_id,
    $(cv_dash c7) AS clinical_significance, toInt8OrZero(c8) AS clin_sig_simple,
    $(cv_date c9) AS last_evaluated,
    if(toInt64OrZero(c10) > 0, toUInt64(c10), NULL) AS rs_id,
    $(cv_dash c11) AS dbvar,
    $(cv_list c12) AS rcv_accessions,
    $(cv_dash c13) AS phenotype_ids,
    $(cv_list c14) AS phenotypes,
    c15 AS origin, c16 AS origin_simple,
    c18 AS chromosome_accession,
    $(cv_dash c22) AS reference_allele, $(cv_dash c23) AS alternate_allele,
    $(cv_dash c24) AS cytogenetic,
    $(cv_dash c25) AS review_status, toUInt16OrZero(c26) AS number_submitters,
    $(cv_dash c27) AS guidelines, c28 = 'Y' AS tested_in_gtr,
    $(cv_dash c29) AS other_ids, toUInt8OrZero(c30) AS submitter_categories,
    toUInt32OrZero(c32) AS position_vcf,
    $(cv_dash c33) AS ref_vcf, $(cv_dash c34) AS alt_vcf,
    $(cv_dash c35) AS somatic_clinical_impact, $(cv_date c36) AS somatic_clinical_impact_last_evaluated,
    $(cv_dash c37) AS review_status_clinical_impact,
    $(cv_dash c38) AS oncogenicity, $(cv_date c39) AS oncogenicity_last_evaluated,
    $(cv_dash c40) AS review_status_oncogenicity,
    $(cv_list c41) AS scvs_germline, $(cv_list c42) AS scvs_somatic, $(cv_list c43) AS scvs_oncogenicity
FROM table
EOF
}

cv_submissions_select() {
    cat <<EOF
SELECT
    toUInt32(c1) AS variation_id, c11 AS scv, c10 AS submitter,
    c2 AS clinical_significance, $(cv_date c3) AS last_evaluated,
    $(cv_dash c4) AS description, $(cv_dash c5) AS submitted_phenotype, $(cv_dash c6) AS reported_phenotype,
    c7 AS review_status, c8 AS collection_method, c9 AS origin_counts,
    $(cv_dash c12) AS submitted_gene_symbol, $(cv_dash c13) AS explanation_of_interpretation,
    $(cv_dash c14) AS somatic_clinical_impact, $(cv_dash c15) AS oncogenicity,
    c16 = 'yes' AS contributes_to_aggregate
FROM table
EOF
}

# cv_load <table> <file> <header> <ncols> <select function>
cv_load() {
    local t="$1" f="$2" header="$3" ncols="$4" sel="$5" url h epoch got n src_n s
    url="$CV_BASE/$f"
    h="$(bio_head "$url")"; epoch="${h%%$'\t'*}"
    if [ "${CV_FORCE:-0}" != 1 ] && [ "$(ch_query "SELECT count() FROM \`$DB\`.clinvar_snapshots FINAL
            WHERE table_name = '$t' AND source_modified = toDateTime($epoch)")" != 0 ]; then
        log "$t: the $(date -u -d "@$epoch" +%F) file is already loaded"; return 0
    fi
    # The header is the last '#' line before the data; submission_summary has 18 lines of
    # column documentation above it.
    got="$(curl -fsS -A "$BIO_UA" "$url" | zcat 2>/dev/null | head -50 | grep '^#' | tail -1 | tr -d '\r')" || true
    [ "$got" = "$header" ] || die "$f has a new header; the positional read would misplace columns: $got"
    # Counted from the file on its own pass, independently of the insert. Cheap: a few hundred MB.
    src_n="$(curl -fsS -A "$BIO_UA" "$url" | zcat | grep -vc '^#')" || die "could not count $f"
    s="$(create_staging "$t")"
    log "$t: loading $f ($src_n rows) of $(date -u -d "@$epoch" '+%F %T')"
    curl -fsS -A "$BIO_UA" "$url" | zcat | grep -v '^#' \
        | ch_insert_local "$s" "$($sel)" --input-format TSVRaw --structure "$(cv_structure "$ncols")" \
        || die "the load of $f failed"
    n="$(table_rows "$s")"
    [ "$n" = "$src_n" ] || die "$t: staged $n of $src_n rows; not swapping"
    replace_from_staging "$t" "$s"
    ch_query "INSERT INTO \`$DB\`.clinvar_snapshots VALUES ('$t', toDateTime($epoch), $src_n, $n, now())"
    log "$t: $n rows"
}

cv_run() {
    cv_load clinvar_variants variant_summary.txt.gz "$CV_VARIANT_HEADER" 43 cv_variants_select
    cv_load clinvar_submissions submission_summary.txt.gz "$CV_SUBMISSION_HEADER" 16 cv_submissions_select
}
