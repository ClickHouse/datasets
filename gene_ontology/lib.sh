# The Gene Ontology and the GO Consortium's annotations.
#
#   https://purl.obolibrary.org/obo/go/go-basic.obo               ~32 MB, the ontology -> go_terms
#   http://current.geneontology.org/annotations/gaf/*.gaf.gz      ~190 files, ~360 MB -> go_annotations
#
# Licence: CC BY 4.0 (the ontology header: terms:license http://creativecommons.org/licenses/by/4.0/;
# the annotations likewise, per geneontology.org/docs/go-citation-policy). Monthly releases.
#
# Not loaded: EBI GOA's goa_uniprot_all.gaf.gz (28 GB), the electronic (IEA) annotation of all of
# UniProt; those terms are in uniprot_proteins.cross_references as well.

source "$REPO_ROOT/lib/bio/tools.sh"

GO_OBO="${GO_OBO:-https://purl.obolibrary.org/obo/go/go-basic.obo}"
GO_GAF_INDEX="${GO_GAF_INDEX:-http://current.geneontology.org/annotations/gaf/index.html}"

go_load_terms() {
    local s n src_n
    curl -fsSL -A "$BIO_UA" "$GO_OBO" -o "$WORK_DIR/go.obo" || die "could not fetch go-basic.obo"
    src_n="$(grep -c '^\[Term\]$' "$WORK_DIR/go.obo")"
    s="$(create_staging go_terms)"
    # The whole file is one string; stanzas are split on blank lines and each line of a [Term]
    # stanza is "key: value". Quoted heredoc: what follows is SQL as written.
    ch_insert_local "$s" "$(cat <<'EOF'
WITH arrayFilter(l -> l != '', splitByChar('\n', st)) AS lines,
     (k) -> arrayMap(l -> substring(l, length(k) + 3), arrayFilter(l -> startsWith(l, concat(k, ': ')), lines)) AS vals
SELECT
    vals('id')[1] AS id,
    vals('name')[1] AS name,
    vals('namespace')[1] AS namespace,
    extract(vals('def')[1], '^"((?:[^"\\\\]|\\\\.)*)"') AS definition,
    arrayMap(x -> trimBoth(x), splitByChar(',', extract(vals('def')[1], '\\[([^\\]]*)\\]\\s*$'))) AS definition_refs,
    vals('is_obsolete')[1] = 'true' AS is_obsolete,
    vals('replaced_by') AS replaced_by,
    vals('consider') AS consider,
    vals('alt_id') AS alt_ids,
    arrayMap(x -> (extract(x, '^"((?:[^"\\\\]|\\\\.)*)"'), extract(x, '"\\s+([A-Z]+)')), vals('synonym')) AS synonyms,
    arrayMap(x -> splitByChar(' ', x)[1], vals('is_a')) AS is_a,
    arrayMap(x -> (splitByChar(' ', x)[1], splitByChar(' ', x)[2]), vals('relationship')) AS relationships,
    vals('xref') AS xrefs,
    vals('subset') AS subsets,
    vals('comment')[1] AS comment
FROM (SELECT arrayJoin(splitByString('\n\n', blob)) AS st FROM table)
WHERE startsWith(st, '[Term]')
EOF
)" --input-format RawBLOB --structure 'blob String' < "$WORK_DIR/go.obo" || die "the terms load failed"
    n="$(table_rows "$s")"
    [ "$n" = "$src_n" ] || die "go_terms: staged $n of $src_n terms"
    replace_from_staging go_terms "$s"
    log "go_terms: $n terms"
}

go_load_annotations() {
    local s urls u f n total=0 src
    urls="$(curl -fsSL -A "$BIO_UA" "$GO_GAF_INDEX" | grep -oE 'href="[^"]+\.gaf\.gz"' | cut -d'"' -f2 | sort -u)"
    [ "$(grep -c . <<<"$urls")" -ge 100 ] || die "only $(grep -c . <<<"$urls") GAF files listed"
    s="$(create_staging go_annotations)"
    for u in $urls; do
        f="${u##*/}"
        # A GAF can hold nothing but its header comments (CLAL4-mod, 2026-07); grep then matches
        # nothing, which under pipefail would read as a failed download.
        curl -fsSL -A "$BIO_UA" "$u" | pigz -dc | { grep -v '^!' || true; } > "$WORK_DIR/gaf.tsv" || die "could not fetch $u"
        src="$(grep -c . "$WORK_DIR/gaf.tsv" || true)"
        [ "$src" -gt 0 ] || continue
        ch_insert_local "$s" "
            SELECT
                '$f' AS source_file, c1 AS db, c2 AS object_id, c3 AS symbol, c4 AS qualifier, c5 AS go_id,
                splitByChar('|', c6) AS references, c7 AS evidence,
                arrayFilter(x -> x != '', splitByChar('|', c8)) AS with_from, c9 AS aspect, c10 AS object_name,
                arrayFilter(x -> x != '', splitByChar('|', c11)) AS synonyms, c12 AS object_type,
                arrayMap(x -> toUInt32OrZero(replaceOne(x, 'taxon:', '')), splitByChar('|', c13)) AS tax_ids,
                toDate32(parseDateTimeOrZero(c14, '%Y%m%d')) AS date, c15 AS assigned_by, c16 AS annotation_extension, c17 AS gene_product_form
            FROM file('$WORK_DIR/gaf.tsv', TSVRaw, '$(seq 1 17 | sed 's/^/c/; s/$/ String/' | paste -sd, -)')" \
            || die "the load of $f failed"
        total=$((total + src))
    done
    n="$(table_rows "$s")"
    [ "$n" = "$total" ] || die "go_annotations: staged $n of $total lines"
    replace_from_staging go_annotations "$s"
    log "go_annotations: $n annotations from $(grep -c . <<<"$urls") files"
}
