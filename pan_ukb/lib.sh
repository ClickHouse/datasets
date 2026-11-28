# Pan-UK Biobank GWAS summary statistics, from s3://pan-ukb-us-east-1 (AWS Open Data):
#
#   sumstats_release/phenotype_manifest.tsv.bgz       7,221 phenotypes, file names and sizes
#   sumstats_flat_files/<phenotype>.tsv.bgz            one per phenotype, ~2.2 GB, ~28 M variants
#
# 6.7 TiB in all, about 200 billion rows - weeks of writer time. Licence: "The GWAS results data
# produced by the Pan-UKB are available free of restrictions under the Creative Commons Attribution
# 4.0 International (CC BY 4.0)", with the conditions that use is bound by UK Biobank's terms and
# that users do not attempt to re-identify participants; these are aggregate statistics.
#
# Each file is inserted straight into the table, PU_JOBS at a time; a file is in the ledger once
# its inserted rows equal the lines the loader read from it. The table is a ReplacingMergeTree, so
# a file retried after a failure collapses with its first attempt - no staging, which at 7,221
# files would cost a million object copies on this disk.

source "$REPO_ROOT/lib/bio/tools.sh"

PU_BASE="${PU_BASE:-https://pan-ukb-us-east-1.s3.amazonaws.com}"
PU_JOBS="${PU_JOBS:-2}"
PU_HEADER=$'chr\tpos\tref\talt\taf_meta_hq\tbeta_meta_hq\tse_meta_hq\tneglog10_pval_meta_hq\tneglog10_pval_heterogeneity_hq\taf_meta\tbeta_meta\tse_meta\tneglog10_pval_meta\tneglog10_pval_heterogeneity\taf_AFR\taf_AMR\taf_CSA\taf_EAS\taf_EUR\taf_MID\tbeta_AFR\tbeta_AMR\tbeta_CSA\tbeta_EAS\tbeta_EUR\tbeta_MID\tse_AFR\tse_AMR\tse_CSA\tse_EAS\tse_EUR\tse_MID\tneglog10_pval_AFR\tneglog10_pval_AMR\tneglog10_pval_CSA\tneglog10_pval_EAS\tneglog10_pval_EUR\tneglog10_pval_MID\tlow_confidence_AFR\tlow_confidence_AMR\tlow_confidence_CSA\tlow_confidence_EAS\tlow_confidence_EUR\tlow_confidence_MID'
# Binary traits add allele frequencies among cases and controls; a file has those its groups have.
PU_HEADER="$PU_HEADER"$'\taf_cases_meta_hq\taf_controls_meta_hq\taf_cases_meta\taf_controls_meta\taf_cases_AFR\taf_cases_AMR\taf_cases_CSA\taf_cases_EAS\taf_cases_EUR\taf_cases_MID\taf_controls_AFR\taf_controls_AMR\taf_controls_CSA\taf_controls_EAS\taf_controls_EUR\taf_controls_MID'

# pu_stats_sql <header> - the statistics columns of one file, by position, each aliased with its
# header name. A file has only the columns its phenotype has: no _hq meta-analysis, or no column for
# an ancestry group with too few cases (biomarkers-30820 has 34 of the 44). The insert is FORMAT
# Native, which matches columns by NAME, so a column a file lacks is NULL, and an unaliased
# expression would be dropped in silence (see the loader traps).
pu_stats_sql() {
    local i=0 name out=""
    while IFS= read -r name; do
        i=$((i + 1))
        [ "$i" -ge 5 ] || continue
        case "$name" in
            low_confidence_*) out="$out, if(c$i = 'NA', NULL, c$i = 'true') AS \`$name\`" ;;
            *)                out="$out, toFloat32OrNull(c$i) AS \`$name\`" ;;
        esac
    done < <(tr '\t' '\n' <<<"$1")
    echo "${out#, }"
}

pu_manifest() {
    local s n names
    bio_stream "$PU_BASE/sumstats_release/phenotype_manifest.tsv.bgz" | pigz -dc > "$WORK_DIR/manifest.tsv" \
        || die "no manifest"
    # Every column into a Map, keyed by the header's names.
    names="$(head -1 "$WORK_DIR/manifest.tsv" | tr '\t' '\n' | sed "s/'/''/g; s/^/'/; s/\$/'/" | paste -sd, -)"
    tail -n +2 "$WORK_DIR/manifest.tsv" > "$WORK_DIR/manifest.body"
    s="$(create_staging pan_ukb_phenotypes)"
    ch_insert_local "$s" "
        SELECT
            replaceRegexpOne(m['filename'], '\\\\.tsv\\\\.bgz\$', '') AS phenotype,
            m['trait_type'] AS trait_type, m['phenocode'] AS phenocode, m['pheno_sex'] AS pheno_sex,
            m['description'] AS description, m['category'] AS category,
            toUInt32OrNull(m['n_cases_full_cohort_both_sexes']) AS n_cases_full_cohort_both_sexes,
            arrayFilter(x -> x != '', splitByChar(',', m['pops_pass_qc'])) AS pops_pass_qc,
            m AS fields
        FROM (SELECT mapFromArrays([$names], splitByChar('\t', line)) AS m
              FROM file('$WORK_DIR/manifest.body', LineAsString, 'line String'))" \
        || die "the manifest load failed"
    n="$(table_rows "$s")"
    [ "$n" -gt 7000 ] || die "only $n phenotypes"
    [ "$(ch_query "SELECT countIf(phenotype = '') FROM \`$DB\`.\`$s\`")" = 0 ] || die "phenotypes without a file name"
    replace_from_staging pan_ukb_phenotypes "$s"
    log "pan_ukb_phenotypes: $n"
}

pu_file() {
    local ph="$1" bytes="$2" f qid got lines hdr ncol
    f="sumstats_flat_files/$ph.tsv.bgz"
    # The header first, from the first bgzip blocks: it decides which columns this file has.
    hdr="$(curl -fsS -A "$BIO_UA" -r 0-1048575 "$PU_BASE/$f" | pigz -dc 2>/dev/null | head -1)" || true
    [ "$(cut -f1-4 <<<"$hdr")" = $'chr\tpos\tref\talt' ] || { warn "$ph: unexpected header: ${hdr:0:120}"; return 1; }
    [ -z "$(comm -23 <(tr '\t' '\n' <<<"$hdr" | sort) <(tr '\t' '\n' <<<"$PU_HEADER" | sort))" ] \
        || { warn "$ph: columns the table does not have: $(comm -23 <(tr '\t' '\n' <<<"$hdr" | sort) <(tr '\t' '\n' <<<"$PU_HEADER" | sort) | tr '\n' ' ')"; return 1; }
    ncol="$(tr '\t' '\n' <<<"$hdr" | grep -c .)"
    local CH_INSERT_ARGS=(--min_insert_block_size_rows 5000000 --min_insert_block_size_bytes 268435456 --max_insert_threads 1)
    qid="pan_ukb-$ph-$BASHPID-$RANDOM"
    # The header is checked inside the stream: awk passes the data lines on, counts them, and exits
    # 3 on a header it does not know - one read of the 2 GB file, not two. (awk runs END after
    # exit, so the count is only written when the header matched.)
    if ! bio_stream "$PU_BASE/$f" | pigz -dc \
         | awk -v h="$hdr" -v out="$WORK_DIR/$ph.lines" \
               'NR == 1 { if ($0 != h) { bad = 1; exit 3 } next } { print; n++ } END { if (!bad) print n + 0 > out }' \
         | INSERT_QUERY_ID="$qid" ch_insert_local pan_ukb_sumstats "
             SELECT '$ph' AS phenotype, c1 AS chrom, toUInt32(c2) AS pos, c3 AS ref, c4 AS alt, $(pu_stats_sql "$hdr")
             FROM table" --input-format TSVRaw --structure "$(seq 1 "$ncol" | sed 's/^/c/; s/$/ String/' | paste -sd, -)"; then
        warn "$ph: the load failed"; return 1
    fi
    lines="$(cat "$WORK_DIR/$ph.lines" 2>/dev/null)"; rm -f "$WORK_DIR/$ph.lines"
    got="$(inserted_rows "$qid")"
    [ -n "$lines" ] && [ "$got" = "$lines" ] || { warn "$ph: inserted $got of ${lines:-?} lines"; return 1; }
    ch_query "INSERT INTO \`$DB\`.pan_ukb_files VALUES ('$ph', '$f', $bytes, $lines, now())"
    log "$ph: $lines variants"
}

pu_run() {
    local pending ph bytes failed=0
    pu_manifest
    pending="$(ch_query "
        SELECT p.phenotype, toUInt64OrZero(p.fields['size_in_bytes'])
        FROM \`$DB\`.pan_ukb_phenotypes AS p
        LEFT ANTI JOIN (SELECT phenotype FROM \`$DB\`.pan_ukb_files FINAL) AS f USING (phenotype)
        ORDER BY p.phenotype")"
    log "$(grep -c . <<<"$pending" || true) of $(table_rows pan_ukb_phenotypes) phenotypes pending, $PU_JOBS at a time"
    while IFS=$'\t' read -r ph bytes; do
        [ -n "$ph" ] || continue
        while [ "$(jobs -rp | wc -l)" -ge "$PU_JOBS" ]; do wait -n || failed=$((failed + 1)); done
        [ "$failed" -lt 10 ] || die "$failed files failed; stopping"
        pu_file "$ph" "$bytes" &
    done <<<"$pending"
    while [ "$(jobs -rp | wc -l)" -gt 0 ]; do wait -n || failed=$((failed + 1)); done
    [ "$failed" = 0 ] || die "$failed file(s) failed; re-run to retry them"
    log "done"
}
