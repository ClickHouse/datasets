# AlphaFold Protein Structure Database: one row per predicted structure, from the per-provider
# metadata CSVs EMBL-EBI publishes alongside the models.
#
# https://ftp.ebi.ac.uk/pub/databases/alphafold/release/metadata/<provider>_<yyyy_mm>.csv
#   gdm_2025_09.csv   95 GB, 241 M rows - Google DeepMind's predictions of UniProt (v6, 2025-09)
#   atbc_*.csv        5 GB, AllTheBacteria genomes, outside UniProt
#   bfvd_*.csv, ntdx_*.csv, vr3d_*.csv   small community sets
#
# License: CC BY 4.0, per the AlphaFold DB terms (https://alphafold.ebi.ac.uk/faq). The listing is
# read on every run, so a new provider file is picked up without a code change - provided its
# columns are one of the two layouts below; anything else stops the load.
#
# Read server-side with url(): nothing is stored on the local disk.

source "$REPO_ROOT/lib/bio/tools.sh"

AF_BASE="${AF_BASE:-https://ftp.ebi.ac.uk/pub/databases/alphafold/release/metadata}"

AF_HEADER_A='modelEntityId,uniprotAccession,providerId,globalMetricValue,sequenceStart,sequenceEnd,taxId,organismScientificName,sequence,fractionPlddtLow,fractionPlddtConfident,fractionPlddtVeryHigh'
AF_HEADER_B='modelEntityId,uniprotAccession,providerId,globalMetricValue,isFragment,sequenceStart,sequenceEnd,taxId,organismScientificName,sequence,fractionPlddtLow,fractionPlddtConfident,fractionPlddtVeryHigh'
AF_HEADER_C="$AF_HEADER_B,otherTaxIds,otherOrganismScientificNames"

# af_list -> "<file>\t<epoch>\t<bytes>" per CSV in the metadata directory
af_list() {
    local html
    html="$(curl -fsS --max-time 120 "$AF_BASE/")" || die "could not list $AF_BASE"
    grep -oE 'href="[a-z0-9]+_[0-9]{4}_[0-9]{2}\.csv"' <<<"$html" | cut -d'"' -f2 | sort -u \
        | while read -r f; do printf '%s\t%s\n' "$f" "$(bio_head "$AF_BASE/$f")"; done
}

# af_select <file> <header> -> the SELECT reading one provider file into alphafold_models' columns
af_select() {
    local f="$1" header="$2" frag="false" other_ids="[]" other_names="[]" structure="" c
    for c in $(tr ',' ' ' <<<"$header"); do structure="$structure${structure:+, }$c String"; done
    case "$header" in
        "$AF_HEADER_A") ;;
        "$AF_HEADER_B") frag="isFragment = 'true'" ;;
        "$AF_HEADER_C") frag="isFragment = 'true'"
                        other_ids="arrayMap(x -> toUInt32OrZero(trimBoth(x)), arrayFilter(x -> trimBoth(x) != '', splitByChar(',', trim(BOTH '[]' FROM otherTaxIds))))"
                        other_names="arrayFilter(x -> x != '', arrayMap(x -> trimBoth(x), splitByString(', ', trim(BOTH '[]' FROM otherOrganismScientificNames))))" ;;
        *) die "$f has columns this loader does not know: $header" ;;
    esac
    cat <<EOF
SELECT
    modelEntityId AS model_id,
    uniprotAccession AS uniprot_accession,
    providerId AS provider,
    toFloat32OrZero(globalMetricValue) AS mean_plddt,
    $frag AS is_fragment,
    toUInt32OrZero(sequenceStart) AS sequence_start,
    toUInt32OrZero(sequenceEnd) AS sequence_end,
    toUInt32OrZero(taxId) AS tax_id,
    organismScientificName AS organism,
    $other_ids AS other_tax_ids,
    $other_names AS other_organisms,
    toFloat32OrZero(fractionPlddtLow) AS fraction_plddt_low,
    toFloat32OrZero(fractionPlddtConfident) AS fraction_plddt_confident,
    toFloat32OrZero(fractionPlddtVeryHigh) AS fraction_plddt_very_high,
    sequence
FROM url('$AF_BASE/$f', CSV, '$structure')
SETTINGS input_format_csv_skip_first_lines = 1, max_download_threads = 4,
         http_connection_timeout = 60, http_receive_timeout = 600, http_max_tries = 20
EOF
}

af_run() {
    local list f epoch bytes header s n total=0 changed=0 rows_file
    list="$(af_list)"
    [ "$(grep -c . <<<"$list")" -ge 1 ] && grep -q '^gdm_' <<<"$list" \
        || die "the metadata listing has no gdm_*.csv; refusing to load a partial database"
    while IFS=$'\t' read -r f epoch bytes; do
        [ "$(ch_query "SELECT count() FROM \`$DB\`.alphafold_snapshots FINAL
                       WHERE file = '$f' AND modified = toDateTime($epoch)")" != 0 ] || changed=1
    done <<<"$list"
    if [ "$changed" = 0 ] && [ "${AF_FORCE:-0}" != 1 ]; then
        log "every metadata file is already loaded"; return 0
    fi

    # Each file goes into a staging table of its own and is moved into the combined one only when
    # complete. ftp.ebi.ac.uk is slow (~1 MB/s a connection here) and drops connections - the first
    # load lost atbc to "SSL handshake timed out" twenty minutes in - so a file is retried on its
    # own rather than taking the 95 GB gdm file down with it.
    s="$(create_staging alphafold_models)"
    rows_file="$WORK_DIR/rows.tsv"; : > "$rows_file"
    local fs try
    while IFS=$'\t' read -r f epoch bytes; do
        header="$(curl -fsS -r 0-4095 "$AF_BASE/$f" | head -1 | tr -d '\r')" || true
        fs="alphafold_models_stage_${f%%_*}"
        for try in 1 2 3; do
            create_staging alphafold_models "$fs" >/dev/null
            log "$f: $bytes bytes (attempt $try)"
            if ch_query "INSERT INTO \`$DB\`.\`$fs\` $(af_select "$f" "$header")" \
                   --max_insert_threads 4 --min_insert_block_size_rows 20000000 --min_insert_block_size_bytes 1000000000; then
                break
            fi
            warn "$f: attempt $try failed"
            [ "$try" -lt 3 ] || die "the load of $f failed three times"
            sleep 300
        done
        n="$(table_rows "$fs")"
        [ "$n" -gt 0 ] || die "$f loaded no rows"
        append_from_staging "$s" "$fs"
        log "$f: $n models"
        printf '%s\t%s\t%s\t%s\n' "$f" "$epoch" "$bytes" "$n" >> "$rows_file"
        total=$((total + n))
    done <<<"$list"

    replace_from_staging alphafold_models "$s"
    while IFS=$'\t' read -r f epoch bytes n; do
        ch_query "INSERT INTO \`$DB\`.alphafold_snapshots VALUES ('$f', toDateTime($epoch), $bytes, $n, now())"
    done < "$rows_file"
    log "done: $total models"
}
