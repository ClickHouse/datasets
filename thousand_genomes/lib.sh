# The 1000 Genomes Project's high-coverage (30x) phased panel: SNVs, indels and structural variants
# of 3,202 genomes (NYGC, Byrska-Bishop et al., Cell 2022), with every genotype, from
# https://ftp.1000genomes.ebi.ac.uk/vol1/ftp/data_collections/1000G_2504_high_coverage/working/20220422_3202_phased_SNV_INDEL_SV/
# - one VCF per chromosome, ~33 GB. (The s3://1000genomes copies of these files are 0-byte
# placeholders; the EBI FTP is the source.)
#
# License: no restriction on use; the data reuse README asks for the Coriell acknowledgement and a
# citation of Byrska-Bishop et al. A frozen release: populate only.
#
# Genotypes are stored sparsely: lib/bio/vcf2tsv's genotype mode lists, per variant, the indexes of
# the samples carrying the alternate allele on each haplotype and those with no call. Everything
# else at a site is the reference. 3,202 samples x ~73 M variants would be 234 billion genotype
# cells; as carrier lists it is one row per variant.

source "$REPO_ROOT/lib/bio/tools.sh"

KG_BASE="${KG_BASE:-https://ftp.1000genomes.ebi.ac.uk/vol1/ftp/data_collections/1000G_2504_high_coverage}"
KG_PANEL="$KG_BASE/working/20220422_3202_phased_SNV_INDEL_SV"

kg_samples() {
    local s n
    curl -fsS -A "$BIO_UA" "$KG_BASE/20130606_g1k_3202_samples_ped_population.txt" | tail -n +2 | tr ' ' '\t' > "$WORK_DIR/ped.tsv" \
        || die "no sample table"
    [ -s "$WORK_DIR/samples.txt" ] || die "the sample order is taken from the VCFs; load a chromosome first"
    s="$(create_staging thousand_genomes_samples)"
    ch_insert_local "$s" "
        SELECT toUInt16(o.i - 1) AS sample_index, o.sample, p.c1 AS family,
               if(p.c3 = '0', '', p.c3) AS father, if(p.c4 = '0', '', p.c4) AS mother,
               multiIf(p.c5 = '1', 'male', p.c5 = '2', 'female', '') AS sex, p.c6 AS population, p.c7 AS superpopulation
        FROM (SELECT rowNumberInAllBlocks() + 1 AS i, sample FROM file('$WORK_DIR/samples.txt', LineAsString, 'sample String')) AS o
        LEFT JOIN file('$WORK_DIR/ped.tsv', TSVRaw, 'c1 String, c2 String, c3 String, c4 String, c5 String, c6 String, c7 String') AS p ON p.c2 = o.sample
        SETTINGS max_threads = 1, input_format_parallel_parsing = 0" || die "samples failed"
    n="$(table_rows "$s")"
    [ "$n" = 3202 ] || die "thousand_genomes_samples: $n samples, expected 3202"
    [ "$(ch_query "SELECT countIf(population = '') FROM \`$DB\`.\`$s\`")" = 0 ] || die "samples missing from the population table"
    replace_from_staging thousand_genomes_samples "$s"
}

kg_file() {
    local f="$1" chrom s rec unknown n v2t info
    chrom="$(grep -oE 'chr[0-9XY]+' <<<"$f")"
    info="$(curl -fsS -A "$BIO_UA" -r 0-4000000 "$KG_PANEL/$f" | zcat 2>/dev/null | grep '^##INFO' | sed -E 's/##INFO=<ID=([^,]+),.*/\1/')" || true
    # Every INFO field of the file must be one the schema has (chrX has eleven more than the
    # autosomes; the schema was generated from chrX, the superset).
    [ -z "$(comm -23 <(sort <<<"$info") <(sort "$DATASET_DIR/schema/fields_thousand_genomes_variants.txt"))" ] \
        || die "$f has INFO fields the schema does not; regenerate with lib/bio/vcf-schema.py"
    v2t="$(bio_tool vcf2tsv)"
    s="$(create_staging thousand_genomes_variants "thousand_genomes_variants_stage")"
    log "$f"
    local CH_INSERT_ARGS=(--min_insert_block_size_rows 1000000 --min_insert_block_size_bytes 268435456 --max_insert_threads 1)
    bio_stream "$KG_PANEL/$f" | pigz -dc \
        | "$v2t" "$DATASET_DIR/schema/fields_thousand_genomes_variants.txt" "$WORK_DIR/samples.$chrom.txt" 2> "$WORK_DIR/$chrom.log" \
        | ch_insert_local "$s" "$(cat "$DATASET_DIR/schema/select_thousand_genomes_variants.sql")" \
              --input-format TSV --structure "$(cat "$DATASET_DIR/schema/structure_thousand_genomes_variants.txt")" \
        || die "$f failed: $(cat "$WORK_DIR/$chrom.log")"
    rec="$(grep -oE '^vcf2tsv: [0-9]+ records' "$WORK_DIR/$chrom.log" | awk '{print $2}')"
    unknown="$(grep -oE '[0-9]+ with fields' "$WORK_DIR/$chrom.log" | awk '{print $1}')"
    n="$(table_rows "$s")"
    [ -n "$rec" ] && [ "$n" = "$rec" ] && [ "$unknown" = 0 ] || die "$f: staged $n of ${rec:-?} records (${unknown:-?} with unknown fields)"
    # The genotype columns are sample indexes, so every file must list the samples in one order.
    if [ -s "$WORK_DIR/samples.txt" ]; then
        cmp -s "$WORK_DIR/samples.txt" "$WORK_DIR/samples.$chrom.txt" || die "$f lists its samples in a different order"
    else
        cp "$WORK_DIR/samples.$chrom.txt" "$WORK_DIR/samples.txt"
    fi
    bio_clear_unit thousand_genomes_variants "chrom = '$chrom'"
    append_from_staging thousand_genomes_variants "$s"
    ch_query "INSERT INTO \`$DB\`.thousand_genomes_files VALUES ('$f', '$chrom', $rec, now())"
}

kg_run() {
    local files f
    files="$(curl -fsS -A "$BIO_UA" "$KG_PANEL/" | grep -oE 'href="1kGP_high_coverage_Illumina\.chr[0-9XY]+\.[^"]+\.vcf\.gz"' | cut -d'"' -f2 | sort -u)"
    [ "$(grep -c . <<<"$files")" -ge 23 ] || die "only $(grep -c . <<<"$files") VCFs listed"
    # A previous run's sample order, if any, from the samples table.
    [ -s "$WORK_DIR/samples.txt" ] || ch_query "SELECT sample FROM \`$DB\`.thousand_genomes_samples ORDER BY sample_index" > "$WORK_DIR/samples.txt" 2>/dev/null || true
    for f in $files; do
        [ "$(ch_query "SELECT count() FROM \`$DB\`.thousand_genomes_files FINAL WHERE file = '$f'")" = 0 ] || continue
        # A long stream from the EBI FTP is sometimes corrupted in transit ("invalid deflate data"),
        # which shows as a truncated record; each attempt restages the file from scratch.
        ( kg_file "$f" ) || { sleep 60; ( kg_file "$f" ); } || { sleep 300; ( kg_file "$f" ); } \
            || die "$f failed three times"
        [ "$(ch_query "SELECT count() FROM \`$DB\`.thousand_genomes_samples")" = 3202 ] || kg_samples
    done
    log "done: $(table_rows thousand_genomes_variants) variants"
}
