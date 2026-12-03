# BioGRID: curated protein and genetic interactions, from
# https://downloads.thebiogrid.org/Download/BioGRID/Latest-Release/BIOGRID-ALL-LATEST.tab3.zip
# (~180 MB zip, one ~1.6 GB tab3 file named for the version, e.g. BIOGRID-ALL-5.0.263.tab3.txt).
#
# License: the MIT License (thebiogrid.org/terms): "Permission is hereby granted, free of charge,
# ... to deal in the Software without restriction, including ... publish, distribute, sublicense,
# and/or sell". Monthly releases. '-' marks a missing value and '|' separates several.

source "$REPO_ROOT/lib/bio/tools.sh"

BG_URL="${BG_URL:-https://downloads.thebiogrid.org/Download/BioGRID/Latest-Release/BIOGRID-ALL-LATEST.tab3.zip}"
BG_HEADER=$'#BioGRID Interaction ID\tEntrez Gene Interactor A\tEntrez Gene Interactor B\tBioGRID ID Interactor A\tBioGRID ID Interactor B\tSystematic Name Interactor A\tSystematic Name Interactor B\tOfficial Symbol Interactor A\tOfficial Symbol Interactor B\tSynonyms Interactor A\tSynonyms Interactor B\tExperimental System\tExperimental System Type\tAuthor\tPublication Source\tOrganism ID Interactor A\tOrganism ID Interactor B\tThroughput\tScore\tModification\tQualifications\tTags\tSource Database\tSWISS-PROT Accessions Interactor A\tTREMBL Accessions Interactor A\tREFSEQ Accessions Interactor A\tSWISS-PROT Accessions Interactor B\tTREMBL Accessions Interactor B\tREFSEQ Accessions Interactor B\tOntology Term IDs\tOntology Term Names\tOntology Term Categories\tOntology Term Qualifier IDs\tOntology Term Qualifier Names\tOntology Term Types\tOrganism Name Interactor A\tOrganism Name Interactor B'

bg_run() {
    local zip="$WORK_DIR/biogrid.zip" name version header src_n s n i cols=""
    curl -fsSL -A "$BIO_UA" "$BG_URL" -o "$zip" || die "could not download BioGRID"
    name="$(unzip -Z1 "$zip" | grep -E '\.tab3\.txt$' | head -1)"
    version="$(sed -E 's/^BIOGRID-ALL-(.*)\.tab3\.txt$/\1/' <<<"$name")"
    [ -n "$version" ] || die "no tab3 file in the zip"
    if [ "${BG_FORCE:-0}" != 1 ] && [ "$(ch_query "SELECT count() FROM \`$DB\`.biogrid_releases FINAL WHERE version = '$version'")" != 0 ]; then
        log "BioGRID $version is already loaded"; rm -f "$zip"; return 0
    fi
    # Streamed out of the zip twice - once to count, once to load - rather than unpacked to the
    # local disk, which is the contended resource on this host.
    header="$({ unzip -p "$zip" "$name" || true; } | head -1)"
    [ "$header" = "$BG_HEADER" ] || die "BioGRID $version has a new header"
    src_n=$(( $(unzip -p "$zip" "$name" | wc -l) - 1 ))
    for i in $(seq 1 37); do cols="$cols${cols:+, }c$i String"; done
    local d="if(%s = '-', '', %s)" l="if(%s = '-', [], splitByChar('|', %s))"
    s="$(create_staging biogrid_interactions)"
    unzip -p "$zip" "$name" | tail -n +2 | ch_insert_local "$s" "
        SELECT
            toUInt64(c1) AS interaction_id, toUInt64OrNull(c2) AS entrez_a, toUInt64OrNull(c3) AS entrez_b,
            toUInt64OrZero(c4) AS biogrid_id_a, toUInt64OrZero(c5) AS biogrid_id_b,
            $(printf "$d" c6 c6) AS systematic_name_a, $(printf "$d" c7 c7) AS systematic_name_b,
            c8 AS symbol_a, c9 AS symbol_b,
            $(printf "$l" c10 c10) AS synonyms_a, $(printf "$l" c11 c11) AS synonyms_b,
            c12 AS experimental_system, c13 AS experimental_system_type, c14 AS author, c15 AS publication,
            toUInt32OrNull(extract(c15, '^PUBMED:([0-9]+)')) AS pubmed_id,
            toUInt32OrZero(c16) AS tax_id_a, toUInt32OrZero(c17) AS tax_id_b,
            c36 AS organism_a, c37 AS organism_b,
            c18 AS throughput, toFloat64OrNull(c19) AS score,
            $(printf "$d" c20 c20) AS modification, $(printf "$d" c21 c21) AS qualifications,
            $(printf "$l" c22 c22) AS tags, c23 AS source_database,
            $(printf "$l" c24 c24) AS swissprot_a, $(printf "$l" c25 c25) AS trembl_a, $(printf "$l" c26 c26) AS refseq_a,
            $(printf "$l" c27 c27) AS swissprot_b, $(printf "$l" c28 c28) AS trembl_b, $(printf "$l" c29 c29) AS refseq_b,
            $(printf "$l" c30 c30) AS ontology_term_ids, $(printf "$l" c31 c31) AS ontology_term_names,
            $(printf "$l" c32 c32) AS ontology_term_categories, $(printf "$l" c33 c33) AS ontology_qualifier_ids,
            $(printf "$l" c34 c34) AS ontology_qualifier_names, $(printf "$l" c35 c35) AS ontology_term_types
        FROM table" --input-format TSVRaw --structure "$cols" || die "the BioGRID load failed"
    n="$(table_rows "$s")"
    [ "$n" = "$src_n" ] || die "staged $n of $src_n interactions"
    replace_from_staging biogrid_interactions "$s"
    ch_query "INSERT INTO \`$DB\`.biogrid_releases VALUES ('$version', $src_n, $n, now())"
    rm -f "$zip"
    log "done: BioGRID $version, $n interactions"
}
