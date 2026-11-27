# The Human Protein Atlas: gene summaries, RNA expression across tissues/cells/cell lines,
# transcript expression, immunohistochemistry and subcellular location, from
# https://www.proteinatlas.org/download/ (proteinatlas.json.gz and download/tsv/*.tsv.zip).
#
# Licence: "The Human Protein Atlas is licensed under the Creative Commons Attribution 4.0
# International License for all copyrightable parts of our database." Releases come about yearly;
# a release is identified by the Last-Modified of proteinatlas.json.gz. Every table is replaced.
#
# Each TSV is read positionally after its header has been checked, so a renamed or reordered
# column stops the load instead of filling a column with the wrong values.

source "$REPO_ROOT/lib/bio/tools.sh"

HPA_BASE="${HPA_BASE:-https://www.proteinatlas.org/download}"

# hpa_tsv <name> <expected header> -> the file's lines without the header, on stdout
hpa_tsv() {
    local zip="$WORK_DIR/$1.zip" h
    curl -fsSL -A "$BIO_UA" "$HPA_BASE/tsv/$1.tsv.zip" -o "$zip" || die "could not fetch $1.tsv.zip"
    h="$({ unzip -p "$zip" || true; } | head -1 | tr -d '\r')"
    [ "$h" = "$2" ] || die "$1.tsv has a new header: $h"
    unzip -p "$zip" | tail -n +2
}

hpa_count() { unzip -p "$WORK_DIR/$1.zip" | tail -n +2 | grep -c . || true; }

hpa_record() { # <table> <released epoch> <source rows> <rows>
    ch_query "INSERT INTO \`$DB\`.hpa_releases VALUES ('$1', toDateTime($2), $3, $4, now())"
}

hpa_run() {
    local released s n src name ds hdr total=0 h
    h="$(bio_head "$HPA_BASE/proteinatlas.json.gz")"; released="${h%%$'\t'*}"
    if [ "${HPA_FORCE:-0}" != 1 ] && [ "$(ch_query "SELECT count() FROM \`$DB\`.hpa_releases FINAL WHERE released = toDateTime($released)")" -ge 5 ]; then
        log "the release of $(date -u -d "@$released" +%F) is already loaded"; return 0
    fi

    # Genes: one JSON object per gene in a top-level array.
    curl -fsSL -A "$BIO_UA" "$HPA_BASE/proteinatlas.json.gz" | pigz -dc > "$WORK_DIR/proteinatlas.json" || die "no proteinatlas.json.gz"
    s="$(create_staging hpa_genes)"
    ch_insert_local "$s" "
        SELECT
            JSONExtractString(j, 'Ensembl') AS ensembl,
            JSONExtractString(j, 'Gene') AS gene,
            JSONExtract(j, 'Gene synonym', 'Array(String)') AS gene_synonyms,
            JSONExtractString(j, 'Gene description') AS description,
            JSONExtract(j, 'Uniprot', 'Array(String)') AS uniprot,
            JSONExtractString(j, 'Chromosome') AS chromosome,
            JSONExtractString(j, 'Position') AS position,
            JSONExtract(j, 'Protein class', 'Array(String)') AS protein_class,
            JSONExtract(j, 'Biological process', 'Array(String)') AS biological_process,
            JSONExtract(j, 'Molecular function', 'Array(String)') AS molecular_function,
            JSONExtract(j, 'Disease involvement', 'Array(String)') AS disease_involvement,
            JSONExtractString(j, 'Evidence') AS evidence,
            JSONExtractString(j, 'RNA tissue specificity') AS rna_tissue_specificity,
            JSONExtractString(j, 'RNA tissue distribution') AS rna_tissue_distribution,
            mapApply((k, v) -> (k, toFloat32OrZero(v)), JSONExtract(j, 'RNA tissue specific nTPM', 'Map(String, String)')) AS rna_tissue_specific_ntpm,
            JSONExtractString(j, 'RNA single cell type specificity') AS rna_single_cell_type_specificity,
            mapApply((k, v) -> (k, toFloat32OrZero(v)), JSONExtract(j, 'RNA single cell type specific nCPM', 'Map(String, String)')) AS rna_single_cell_type_specific_ncpm,
            JSONExtract(j, 'Subcellular location', 'Array(String)') AS subcellular_location,
            j AS doc
        FROM file('$WORK_DIR/proteinatlas.json', JSONAsString, 'j String')" || die "the gene summary load failed"
    n="$(table_rows "$s")"
    src="$(clickhouse local --query "SELECT count() FROM file('$WORK_DIR/proteinatlas.json', JSONAsString, 'j String')")"
    [ "$n" = "$src" ] && [ "$n" -gt 15000 ] || die "hpa_genes: staged $n of $src genes"
    replace_from_staging hpa_genes "$s"; hpa_record hpa_genes "$released" "$src" "$n"
    rm -f "$WORK_DIR/proteinatlas.json"

    # RNA expression: seven long files, one table.
    s="$(create_staging hpa_rna_expression)"
    while IFS='|' read -r name ds hdr; do
        hpa_tsv "$name" "$(tr ',' '\t' <<<"$hdr")" > /dev/null   # fetch and check the header
        src="$(hpa_count "$name")"
        if [ "$(awk -F, '{print NF}' <<<"$hdr")" = 4 ]; then
            unzip -p "$WORK_DIR/$name.zip" | tail -n +2 | ch_insert_local "$s" "
                SELECT '$ds' AS dataset, c1 AS ensembl, c2 AS gene, c3 AS sample, NULL AS tpm, NULL AS ptpm,
                       toFloat32OrZero(c4) AS normalized FROM table" \
                --input-format TSVRaw --structure 'c1 String, c2 String, c3 String, c4 String' || die "$name failed"
        else
            unzip -p "$WORK_DIR/$name.zip" | tail -n +2 | ch_insert_local "$s" "
                SELECT '$ds' AS dataset, c1 AS ensembl, c2 AS gene, c3 AS sample, toFloat32OrNull(c4) AS tpm,
                       toFloat32OrNull(c5) AS ptpm, toFloat32OrZero(c6) AS normalized FROM table" \
                --input-format TSVRaw --structure 'c1 String, c2 String, c3 String, c4 String, c5 String, c6 String' || die "$name failed"
        fi
        total=$((total + src))
        rm -f "$WORK_DIR/$name.zip"
    done <<'EOF'
rna_tissue_consensus|tissue_consensus|Gene,Gene name,Tissue,nTPM
rna_tissue_hpa|tissue_hpa|Gene,Gene name,Tissue,TPM,pTPM,nTPM
rna_tissue_gtex|tissue_gtex|Gene,Gene name,Tissue,TPM,pTPM,nTPM
rna_brain_region_hpa|brain_region|Gene,Gene name,Brain region,TPM,pTPM,nTPM
rna_single_cell_type|single_cell_type|Gene,Gene name,Cell type,nCPM
rna_immune_cell|immune_cell|Gene,Gene name,Immune cell,TPM,pTPM,nTPM
rna_celline|cell_line|Gene,Gene name,Cell line,TPM,pTPM,nTPM
EOF
    n="$(table_rows "$s")"
    [ "$n" = "$total" ] || die "hpa_rna_expression: staged $n of $total rows"
    replace_from_staging hpa_rna_expression "$s"; hpa_record hpa_rna_expression "$released" "$total" "$n"

    # Transcripts: a wide file, TPM / est_counts / nTPM per sample, unpivoted.
    curl -fsSL -A "$BIO_UA" "$HPA_BASE/tsv/transcript_rna_tissue.tsv.zip" -o "$WORK_DIR/tr.zip" || die "no transcript_rna_tissue"
    local header; header="$({ unzip -p "$WORK_DIR/tr.zip" || true; } | head -1 | tr -d '\r')"
    [ "$(cut -f1,2 <<<"$header")" = $'ensgid\tenstid' ] || die "transcript_rna_tissue.tsv has a new layout"
    local cols ncol
    ncol="$(awk -F'\t' '{print NF}' <<<"$header")"
    [ $(( (ncol - 2) % 3 )) = 0 ] || die "transcript_rna_tissue.tsv: $ncol columns is not 2 + 3 per sample"
    cols="$(tr '\t' '\n' <<<"$header" | tail -n +3 | sed "s/'/''/g; s/^/'/; s/$/'/" | paste -sd, -)"
    src=$(( ($(unzip -p "$WORK_DIR/tr.zip" | wc -l) - 1) * (ncol - 2) / 3 ))
    s="$(create_staging hpa_transcript_expression)"
    unzip -p "$WORK_DIR/tr.zip" | tail -n +2 | ch_insert_local "$s" "
        WITH [$cols] AS h, splitByChar('\t', line) AS v
        SELECT v[1] AS ensembl, v[2] AS transcript,
               extract(h[i], '^TPM\\\\.(.*)\\\\.[0-9]+\$') AS tissue,
               toUInt32OrZero(extract(h[i], '\\\\.([0-9]+)\$')) AS sample_id,
               toFloat32OrZero(v[i + 2]) AS tpm, toFloat32OrZero(v[i + 3]) AS est_counts, toFloat32OrZero(v[i + 4]) AS ntpm
        FROM table ARRAY JOIN range(1, length(h) + 1, 3) AS i" \
        --input-format LineAsString --structure 'line String' || die "the transcript load failed"
    n="$(table_rows "$s")"
    [ "$n" = "$src" ] || die "hpa_transcript_expression: staged $n of $src rows"
    replace_from_staging hpa_transcript_expression "$s"; hpa_record hpa_transcript_expression "$released" "$src" "$n"
    rm -f "$WORK_DIR/tr.zip"

    # Immunohistochemistry.
    s="$(create_staging hpa_ihc)"
    hpa_tsv normal_ihc_data $'Gene\tGene name\tTissue\tIHC tissue name\tCell type\tLevel\tReliability' \
        | ch_insert_local "$s" "SELECT c1 AS ensembl, c2 AS gene, c3 AS tissue, c4 AS ihc_tissue, c5 AS cell_type, c6 AS level, c7 AS reliability FROM table" \
              --input-format TSVRaw --structure 'c1 String, c2 String, c3 String, c4 String, c5 String, c6 String, c7 String' || die "the IHC load failed"
    src="$(hpa_count normal_ihc_data)"; n="$(table_rows "$s")"
    [ "$n" = "$src" ] || die "hpa_ihc: staged $n of $src rows"
    replace_from_staging hpa_ihc "$s"; hpa_record hpa_ihc "$released" "$src" "$n"

    # Subcellular location.
    local l="arrayFilter(x -> x != '', splitByChar(';', %s))"
    s="$(create_staging hpa_subcellular)"
    hpa_tsv subcellular_location $'Gene\tGene name\tReliability\tMain location\tAdditional location\tExtracellular location\tEnhanced\tSupported\tApproved\tUncertain\tSingle-cell variation intensity\tSingle-cell variation spatial\tCell cycle dependency\tGO id' \
        | ch_insert_local "$s" "
            SELECT c1 AS ensembl, c2 AS gene, c3 AS reliability,
                   $(printf "$l" c4) AS main_location, $(printf "$l" c5) AS additional_location, $(printf "$l" c6) AS extracellular_location,
                   $(printf "$l" c7) AS enhanced, $(printf "$l" c8) AS supported, $(printf "$l" c9) AS approved, $(printf "$l" c10) AS uncertain,
                   $(printf "$l" c11) AS single_cell_variation_intensity, $(printf "$l" c12) AS single_cell_variation_spatial,
                   $(printf "$l" c13) AS cell_cycle_dependency, $(printf "$l" c14) AS go_ids
            FROM table" --input-format TSVRaw --structure "$(seq 1 14 | sed 's/^/c/; s/$/ String/' | paste -sd, -)" || die "the subcellular load failed"
    src="$(hpa_count subcellular_location)"; n="$(table_rows "$s")"
    [ "$n" = "$src" ] || die "hpa_subcellular: staged $n of $src rows"
    replace_from_staging hpa_subcellular "$s"; hpa_record hpa_subcellular "$released" "$src" "$n"
    log "done: release of $(date -u -d "@$released" +%F)"
}
