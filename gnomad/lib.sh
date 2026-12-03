# gnomAD v4: the Genome Aggregation Database's variant sites, from the public VCFs in
# s3://gnomad-public-us-east-1 (AWS Open Data; also on GCS and Azure).
#
#   release/4.1.1/vcf/genomes/   ~527 GiB, 76,215 genomes   -> gnomad_genomes
#   release/4.1.1/vcf/exomes/    ~186 GiB, 730,947 exomes   -> gnomad_exomes
#   release/4.1/vcf/joint/       ~817 GiB, both combined    -> gnomad_joint
#
# One file per chromosome. License: "The primary data from the gnomAD exomes and genomes are
# available free of restrictions under the Creative Commons Zero Public Domain Dedication", except
# SpliceAI annotations (CC BY-NC 4.0), which are therefore not loaded - see gen-schema.py. Users
# also agree not to attempt to re-identify participants; the sites files hold no individual data.
#
# The INFO column is split by lib/bio/vcf2tsv into one column per field, and the casts are the
# generated schema/select_<dataset>.sql. Everything streams from S3; nothing is stored locally.

source "$REPO_ROOT/lib/bio/tools.sh"

GN_BUCKET="https://gnomad-public-us-east-1.s3.amazonaws.com"
# dataset -> release prefix holding its VCFs. 4.1.1 re-issued the genomes and exomes; the joint
# files were not re-issued and are still 4.1's.
declare -A GN_PREFIX=(
    [genomes]="release/4.1.1/vcf/genomes/"
    [exomes]="release/4.1.1/vcf/exomes/"
    [joint]="release/4.1/vcf/joint/"
)
GN_JOBS="${GN_JOBS:-2}"

# gn_list <dataset> -> "<key>\t<bytes>" per sites VCF, from the bucket listing
gn_list() {
    local prefix="${GN_PREFIX[$1]}" xml token="" all=""
    while :; do
        xml="$(curl -fsS --max-time 120 -G "$GN_BUCKET/" --data-urlencode "list-type=2" \
                    --data-urlencode "prefix=$prefix" ${token:+--data-urlencode "continuation-token=$token"})" \
            || die "could not list $prefix"
        all="$all$(sed 's|<Contents>|\n|g' <<<"$xml" | grep '^<Key>' \
            | sed -E 's|^<Key>([^<]+)</Key>.*<Size>([0-9]+)</Size>.*|\1\t\2|' | grep -E '\.sites\.chr[0-9XYM]+\.vcf\.bgz	')"$'\n'
        grep -q '<IsTruncated>true</IsTruncated>' <<<"$xml" || break
        token="$(grep -oE '<NextContinuationToken>[^<]+' <<<"$xml" | cut -d'>' -f2)"
    done
    grep . <<<"$all"
}

# gn_header_ok <dataset> <key>: the file's INFO ids must be exactly the committed list, in order.
gn_header_ok() {
    local got
    got="$(curl -fsS -r 0-8000000 "$GN_BUCKET/$2" | zcat 2>/dev/null | grep '^##INFO' \
           | sed -E 's/##INFO=<ID=([^,]+),.*/\1/')" || true
    [ "$got" = "$(cat "$DATASET_DIR/schema/fields_$1.txt")" ]
}

# gn_load_file <dataset> <key> <bytes> - one chromosome into its own staging table, then moved in.
gn_load_file() {
    local ds="$1" key="$2" bytes="$3" chrom s n rec unknown log v2t
    chrom="$(grep -oE 'chr[0-9XYM]+' <<<"$key" | head -1)"
    s="gnomad_${ds}_stage_${chrom}"
    log="$WORK_DIR/$ds.$chrom.vcf2tsv"
    gn_header_ok "$ds" "$key" || { warn "$key: its INFO fields differ from schema/fields_$ds.txt; regenerate with gen-schema.py"; return 1; }
    v2t="$(bio_tool vcf2tsv)"
    create_staging "gnomad_$ds" "$s" >/dev/null
    log "$ds $chrom: streaming $bytes bytes"
    local CH_INSERT_ARGS=(--min_insert_block_size_rows 2000000 --min_insert_block_size_bytes 1000000000
                          --max_insert_threads 2)
    if ! bio_stream "$GN_BUCKET/$key" | pigz -dc | "$v2t" "$DATASET_DIR/schema/fields_$ds.txt" 2> "$log" \
         | ch_insert_local "$s" "$(cat "$DATASET_DIR/schema/select_$ds.sql")" \
               --input-format TSV --structure "$(cat "$DATASET_DIR/schema/structure_$ds.txt")"; then
        warn "$ds $chrom: the load failed: $(tr '\n' ' ' < "$log")"
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\` $DROP_LIMITS" || true
        return 1
    fi
    rec="$(grep -oE '^vcf2tsv: [0-9]+ records' "$log" | awk '{print $2}')"
    unknown="$(grep -oE '[0-9]+ with fields not in the list' "$log" | awk '{print $1}')"
    n="$(table_rows "$s")"
    if [ -z "$rec" ] || [ "$n" != "$rec" ] || [ "${unknown:-1}" != 0 ]; then
        warn "$ds $chrom: staged $n rows, the file has ${rec:-?} records, ${unknown:-?} with unknown fields; not moving it in"
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\` $DROP_LIMITS" || true
        return 1
    fi
    bio_clear_unit "gnomad_$ds" "chrom = '$chrom'"
    append_from_staging "gnomad_$ds" "$s"
    ch_query "INSERT INTO \`$DB\`.gnomad_files VALUES ('$ds', '$(cut -d/ -f2 <<<"$key")', '$key', '$chrom', $bytes, $rec, now())"
    log "$ds $chrom: $rec variants"
}

# gn_run <dataset>... - every pending file of the named datasets, GN_JOBS at a time.
gn_run() {
    local ds key bytes pending="" failed=0 running=0 have
    for ds in "$@"; do
        have="$(ch_query "SELECT file FROM \`$DB\`.gnomad_files FINAL WHERE dataset = '$ds'")"
        local list; list="$(gn_list "$ds")"
        [ "$(grep -c . <<<"$list")" -ge 24 ] || die "$ds: only $(grep -c . <<<"$list") VCFs listed; refusing a partial load"
        # Datasets in the order given, largest file first within each: the narrow exome and genome
        # tables finish before the 664-column joint files start.
        pending="$pending$(while IFS=$'\t' read -r key bytes; do
            grep -qxF "$key" <<<"$have" || printf '%s\t%s\t%s\n' "$ds" "$key" "$bytes"
        done <<<"$list" | sort -t$'\t' -k3,3nr)"$'\n'
    done
    pending="$(grep . <<<"$pending" || true)"
    if [ -z "$pending" ]; then log "nothing pending"; return 0; fi
    log "$(grep -c . <<<"$pending") files pending, $GN_JOBS at a time"
    bio_tool vcf2tsv >/dev/null   # built once here, not by every worker at the same moment
    while IFS=$'\t' read -r ds key bytes; do
        while [ "$(jobs -rp | wc -l)" -ge "$GN_JOBS" ]; do wait -n || failed=$((failed + 1)); done
        gn_load_file "$ds" "$key" "$bytes" &
    done <<<"$pending"
    while [ "$(jobs -rp | wc -l)" -gt 0 ]; do wait -n || failed=$((failed + 1)); done
    [ "$failed" = 0 ] || die "$failed file(s) failed; the ledger has the rest, re-run to retry them"
    log "done"
}
