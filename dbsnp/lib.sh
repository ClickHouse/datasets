# dbSNP: NCBI's catalogue of short human genetic variation, from the VCF release at
# https://ftp.ncbi.nlm.nih.gov/snp/latest_release/VCF/ - one bgzipped VCF per assembly:
#
#   GCF_000001405.40.gz   GRCh38.p14   ~28 GB
#   GCF_000001405.25.gz   GRCh37.p13   ~26 GB
#
# Public domain (NCBI: no restrictions on use or redistribution). INFO is split by lib/bio/vcf2tsv;
# the field list is dbsnp/fields.txt, checked against each file's header before loading. A build
# replaces the previous one per assembly: the rows of that assembly are rebuilt in staging and the
# other assembly is copied across, so readers never see a mixed table.

source "$REPO_ROOT/lib/bio/tools.sh"

DS_BASE="${DS_BASE:-https://ftp.ncbi.nlm.nih.gov/snp/latest_release/VCF}"
declare -A DS_FILE=([GRCh38]="GCF_000001405.40.gz" [GRCh37]="GCF_000001405.25.gz")

ds_structure() {
    local s="contig String, pos String, id String, ref String, alt String, qual String, filter String" i
    for i in $(seq 1 "$(grep -c . "$DATASET_DIR/fields.txt")"); do s="$s, f$i String"; done
    echo "$s"
}

# f<N> is the N-th line of fields.txt; the SELECT names them through this lookup so that the
# order in fields.txt is the only place positions live.
ds_f() { echo "f$(grep -nx "$1" "$DATASET_DIR/fields.txt" | cut -d: -f1)"; }

ds_select() {
    local asm="$1"
    # Per-allele lists: '.' (no value for that allele) becomes '', keeping the alignment with
    # [ref] + alts; a record without the field at all gets an empty array, not [''].
    local list="if(%s = '', [], arrayMap(x -> if(x = '.', '', x), splitByChar(',', %s)))"
    cat <<EOF
SELECT
    '$asm' AS assembly,
    -- NC_000001-NC_000024 are the nuclear chromosomes; the mitochondrion is NC_012920 (rCRS),
    -- outside that prefix (2026-11-28: its 9,229 variants had an empty chrom).
    if(startsWith(contig, 'NC_0000') OR startsWith(contig, 'NC_012920.'),
       multiIf(n = 23, 'X', n = 24, 'Y', n = 12920, 'MT', toString(n)), '') AS chrom,
    toUInt32(pos) AS pos,
    toUInt64OrZero($(ds_f RS)) AS rs,
    ref,
    splitByChar(',', alt) AS alts,
    contig,
    toUInt16OrNull($(ds_f dbSNPBuildID)) AS build_id,
    $(ds_f VC) AS variant_class,
    toUInt8OrZero($(ds_f SAO)) AS allele_origin,
    toUInt32OrZero($(ds_f SSR)) AS suspect_reasons,
    arrayMap(p -> (splitByChar(':', p)[1], toUInt32OrZero(splitByChar(':', p)[2])),
             arrayFilter(p -> p != '', splitByChar('|', $(ds_f GENEINFO)))) AS genes,
    arrayMap(p -> (splitByChar(':', p)[1], toUInt32OrZero(splitByChar(':', p)[2])),
             arrayFilter(p -> p != '', splitByChar('|', $(ds_f PSEUDOGENEINFO)))) AS pseudogenes,
    $(ds_f NSF) = '1' AS nonsynonymous_frameshift, $(ds_f NSM) = '1' AS missense,
    $(ds_f NSN) = '1' AS nonsense, $(ds_f SYN) = '1' AS synonymous,
    $(ds_f U3) = '1' AS utr3, $(ds_f U5) = '1' AS utr5,
    $(ds_f ASS) = '1' AS splice_acceptor, $(ds_f DSS) = '1' AS splice_donor, $(ds_f INT) = '1' AS intron,
    $(ds_f R3) = '1' AS gene_region3, $(ds_f R5) = '1' AS gene_region5,
    $(ds_f GNO) = '1' AS has_genotypes, $(ds_f PM) = '1' AS has_publication, $(ds_f PUB) = '1' AS published,
    $(ds_f COMMON) = '1' AS common,
    CAST(mapFromArrays(
        arrayMap(s -> splitByChar(':', s)[1], arrayFilter(s -> s != '', splitByChar('|', $(ds_f FREQ)))),
        arrayMap(s -> arrayMap(x -> toFloat64OrNull(x), splitByChar(',', splitByChar(':', s)[2])), arrayFilter(s -> s != '', splitByChar('|', $(ds_f FREQ))))),
        'Map(LowCardinality(String), Array(Nullable(Float64)))') AS freq,
    $(printf "$list" "$(ds_f CLNHGVS)" "$(ds_f CLNHGVS)") AS clinical_hgvs,
    $(printf "$list" "$(ds_f CLNVI)" "$(ds_f CLNVI)") AS clinical_variant_ids,
    $(printf "$list" "$(ds_f CLNORIGIN)" "$(ds_f CLNORIGIN)") AS clinical_origin,
    $(printf "$list" "$(ds_f CLNSIG)" "$(ds_f CLNSIG)") AS clinical_significance,
    $(printf "$list" "$(ds_f CLNDISDB)" "$(ds_f CLNDISDB)") AS clinical_disease_db,
    $(printf "$list" "$(ds_f CLNDN)" "$(ds_f CLNDN)") AS clinical_disease_name,
    $(printf "$list" "$(ds_f CLNREVSTAT)" "$(ds_f CLNREVSTAT)") AS clinical_review_status,
    $(printf "$list" "$(ds_f CLNACC)" "$(ds_f CLNACC)") AS clinvar_accessions
FROM (SELECT *, toUInt32OrZero(extract(contig, '^NC_0*([0-9]+)\\\\.')) AS n FROM table)
EOF
}

# ds_load <assembly>
ds_load() {
    local asm="$1" file="${DS_FILE[$1]}" url h bytes build hdr s n rec unknown v2t
    url="$DS_BASE/$file"
    h="$(bio_head "$url")"; bytes="${h##*$'\t'}"
    hdr="$(curl -fsS -r 0-3000000 "$url" | zcat 2>/dev/null | grep '^##')" || true
    build="$(grep -oE '^##dbSNP_BUILD_ID=[0-9]+' <<<"$hdr" | cut -d= -f2)"
    [ -n "$build" ] || die "$file: no dbSNP_BUILD_ID in the header"
    [ "$(grep '^##INFO' <<<"$hdr" | sed -E 's/##INFO=<ID=([^,]+),.*/\1/')" = "$(cat "$DATASET_DIR/fields.txt")" ] \
        || die "$file: its INFO fields differ from dbsnp/fields.txt"
    if [ "${DS_FORCE:-0}" != 1 ] && [ "$(ch_query "SELECT count() FROM \`$DB\`.dbsnp_files FINAL
            WHERE assembly = '$asm' AND build = $build AND bytes = $bytes")" != 0 ]; then
        log "$asm: build $build is already loaded"; return 0
    fi
    v2t="$(bio_tool vcf2tsv)"
    s="$(create_staging dbsnp_variants "dbsnp_variants_stage_$asm")"
    log "$asm: streaming build $build, $bytes bytes"
    # Small blocks: the writer's memory is shared, and 50 M-row blocks x 4 threads (5.7 GiB) were
    # what the OvercommitTracker killed twice on 2026-11-27.
    local CH_INSERT_ARGS=(--min_insert_block_size_rows 5000000 --min_insert_block_size_bytes 268435456
                          --max_insert_threads 1)
    bio_stream "$url" | pigz -dc | "$v2t" "$DATASET_DIR/fields.txt" 2> "$WORK_DIR/$asm.vcf2tsv" \
        | ch_insert_local "$s" "$(ds_select "$asm")" --input-format TSV --structure "$(ds_structure)" \
        || die "$asm: the load failed: $(cat "$WORK_DIR/$asm.vcf2tsv")"
    rec="$(grep -oE '^vcf2tsv: [0-9]+ records' "$WORK_DIR/$asm.vcf2tsv" | awk '{print $2}')"
    unknown="$(grep -oE '[0-9]+ with fields' "$WORK_DIR/$asm.vcf2tsv" | awk '{print $1}')"
    n="$(table_rows "$s")"
    [ -n "$rec" ] && [ "$n" = "$rec" ] && [ "$unknown" = 0 ] \
        || die "$asm: staged $n rows, the file has ${rec:-?} records, ${unknown:-?} with unknown fields; not swapping"
    # The other assembly's rows join the staging table, then the whole thing replaces the table.
    ch_query "INSERT INTO \`$DB\`.\`$s\` SELECT * FROM \`$DB\`.dbsnp_variants WHERE assembly != '$asm'" \
        --max_insert_threads 4
    replace_from_staging dbsnp_variants "$s"
    ch_query "INSERT INTO \`$DB\`.dbsnp_files VALUES ('$asm', $build, '$file', $bytes, $rec, now())"
    log "$asm: build $build, $rec RS records"
}
