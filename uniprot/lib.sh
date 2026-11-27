# UniProt: UniProtKB (Swiss-Prot + TrEMBL) parsed from the release flat files, UniProt's id mapping,
# and the UniRef clusters.
#
# https://ftp.uniprot.org/pub/databases/uniprot/current_release/
#   knowledgebase/complete/uniprot_sprot.dat.gz      ~0.7 GB    576 k entries
#   knowledgebase/complete/uniprot_trembl.dat.gz     ~110 GB    154 M entries
#   knowledgebase/idmapping/idmapping_selected.tab.gz  ~6 GB
#   uniref/uniref{100,90,50}/uniref*.fasta.gz         ~63/33/9 GB
#
# UniProt releases every eight weeks; relnotes.txt names the release and states the entry counts,
# which are what each load is checked against. Licence: CC BY 4.0 - "Copyrighted by the UniProt
# Consortium ... Distributed under the Creative Commons Attribution (CC BY 4.0) License".
#
# Everything streams: curl | pigz | parser | clickhouse-local | writer. Nothing is written to the
# local disk, which on this host is the scarce resource (see ncbi_virus/lib.sh).

source "$REPO_ROOT/lib/bio/tools.sh"

UP_BASE="${UP_BASE:-https://ftp.uniprot.org/pub/databases/uniprot/current_release}"

# up_relnotes -> sets UP_RELEASE, UP_SPROT_N, UP_TREMBL_N, UP_UNIREF100_N, UP_UNIREF90_N, UP_UNIREF50_N
up_relnotes() {
    local t
    t="$(curl -fsS --max-time 120 -A "$BIO_UA" "$UP_BASE/relnotes.txt")" || die "could not read relnotes.txt"
    # CRLF, and the counts wrap across lines ("Swiss-Prot: \r\n576,073 entries").
    t="$(tr -d '\r' <<<"$t" | tr '\n' ' ' | tr -s ' ')"
    UP_RELEASE="$(grep -oE 'UniProt Release [0-9]{4}_[0-9]{2}' <<<"$t" | head -1 | awk '{print $3}')"
    UP_SPROT_N="$(grep -oE 'Swiss-Prot: [0-9,]+ entries' <<<"$t" | head -1 | grep -oE '[0-9,]+' | tr -d ,)"
    UP_TREMBL_N="$(grep -oE 'TrEMBL: [0-9,]+ entries' <<<"$t" | head -1 | grep -oE '[0-9,]+' | tr -d ,)"
    UP_UNIREF100_N="$(grep -oE 'UniRef100 Release [0-9_]+ consists of [0-9,]+' <<<"$t" | grep -oE '[0-9,]+$' | tr -d ,)"
    UP_UNIREF90_N="$(grep -oE 'UniRef90 Release [0-9_]+ consists of [0-9,]+' <<<"$t" | grep -oE '[0-9,]+$' | tr -d ,)"
    UP_UNIREF50_N="$(grep -oE 'UniRef50 Release [0-9_]+ consists of [0-9,]+' <<<"$t" | grep -oE '[0-9,]+$' | tr -d ,)"
    [ -n "$UP_RELEASE" ] && [ -n "$UP_SPROT_N" ] && [ -n "$UP_TREMBL_N" ] && [ -n "$UP_UNIREF50_N" ] \
        || die "could not read the release and its entry counts from relnotes.txt"
    log "UniProt $UP_RELEASE: Swiss-Prot $UP_SPROT_N, TrEMBL $UP_TREMBL_N, UniRef100/90/50 $UP_UNIREF100_N/$UP_UNIREF90_N/$UP_UNIREF50_N"
}

up_have() { # <table> <release>
    [ "$(ch_query "SELECT count() FROM \`$DB\`.uniprot_releases FINAL WHERE table_name = '$1' AND release = '$2'")" != 0 ]
}
up_record() { # <table> <source rows> <rows>
    ch_query "INSERT INTO \`$DB\`.uniprot_releases VALUES ('$1', '$UP_RELEASE', $2, $3, now())"
}

# up_stream <url> -> decompressed bytes on stdout. One connection, as the FTP asks; --fail and
# pipefail turn a dropped transfer into a failed load rather than a short one.
up_stream() { curl -fsS -A "$BIO_UA" --retry 3 "$1" | pigz -dc; }

UP_CODES="ID AC DT DE GN OS OG OC OX OH R CC DR PE KW FT SQ"
UP_STRUCTURE='ID String, AC String, DT String, DE String, GN String, OS String, OG String, OC String, OX String, OH String, R String, CC String, DR String, PE String, KW String, FT String, SQ String, seq String'

# The SELECT that turns one embl2tsv row into one uniprot_proteins row. Quoted heredoc: the
# regular expressions go to ClickHouse exactly as written.
up_proteins_select() {
    cat <<'EOF'
SELECT
    accession,
    splitByWhitespace(ID)[1] AS entry_name,
    position(ID, 'Reviewed;') > 0 AS reviewed,
    arrayFilter(x -> x != '' AND x != accession, arrayMap(x -> trimBoth(x), splitByRegexp('[;\n]', AC))) AS secondary_accessions,
    toUInt32OrZero(extract(ID, '(\d+) AA\.')) AS length,
    toUInt32OrZero(extract(SQ, '(\d+) MW')) AS mass_da,
    extract(SQ, '([0-9A-F]{16}) CRC64') AS crc64,
    MD5(seq) AS sequence_md5,
    trimBoth(coalesce(nullIf(extract(DE, '^RecName: Full=([^;{]+)'), ''), extract(DE, '^SubName: Full=([^;{]+)'))) AS protein_name,
    DE AS description,
    arrayDistinct(arrayMap(x -> trimBoth(x), extractAll(DE, 'EC=([0-9n.-]+)'))) AS ec_numbers,
    trimBoth(extract(GN, '(?:^|[;\n ])Name=([^;{]+)')) AS gene,
    arrayFilter(x -> x != '', arrayMap(x -> trimBoth(x),
        arrayFlatten(arrayMap(x -> splitByChar(',', x),
            extractAll(GN, '(?:Name|Synonyms|OrderedLocusNames|ORFNames)=([^;{]+)'))))) AS gene_names,
    trimBoth(replaceRegexpOne(replaceAll(OS, '\n', ' '), '\.$', '')) AS organism,
    toUInt32OrZero(extract(OX, 'NCBI_TaxID=(\d+)')) AS tax_id,
    arrayFilter(x -> x != '', arrayMap(x -> trimBoth(replaceRegexpOne(x, '\.$', '')),
        splitByChar(';', replaceAll(OC, '\n', ' ')))) AS lineage,
    trimBoth(replaceRegexpOne(replaceAll(OG, '\n', ' '), '\.$', '')) AS organelle,
    arrayMap(x -> toUInt32(x), extractAll(OH, 'NCBI_TaxID=(\d+)')) AS host_tax_ids,
    toUInt8OrZero(extract(PE, '^(\d)')) AS protein_existence,
    arrayFilter(x -> x != '', arrayMap(x -> trimBoth(replaceRegexpOne(x, '\.$', '')),
        splitByChar(';', replaceRegexpAll(replaceAll(KW, '\n', ' '), '\{[^}]*\}', '')))) AS keywords,
    toDate32(parseDateTimeBestEffortOrZero(extract(DT, '([0-9]{2}-[A-Z]{3}-[0-9]{4}), integrated'))) AS created,
    toDate32(parseDateTimeBestEffortOrZero(extract(DT, '([0-9]{2}-[A-Z]{3}-[0-9]{4}), sequence version'))) AS sequence_updated,
    toUInt16OrZero(extract(DT, 'sequence version (\d+)')) AS sequence_version,
    toDate32(parseDateTimeBestEffortOrZero(extract(DT, '([0-9]{2}-[A-Z]{3}-[0-9]{4}), entry version'))) AS entry_updated,
    toUInt16OrZero(extract(DT, 'entry version (\d+)')) AS entry_version,
    arrayMap(c -> (trimBoth(extract(c, '^([A-Z][A-Za-z /-]+):')),
                   trimBoth(replaceRegexpAll(replaceRegexpOne(c, '^[A-Z][A-Za-z /-]+:', ''), '\s*\n\s*', ' '))),
             arrayFilter(c -> trimBoth(c) != '', splitByString('-!- ', comments))) AS comment_topics,
    replaceRegexpOne(CC, '\n?-{20,}\n(.|\n)*$', '') AS comments,
    arrayMap(f -> (trimBoth(substring(f, 1, 16)),
                   trimBoth(splitByChar('\n', substring(f, 17))[1]),
                   trimBoth(replaceRegexpAll(arrayStringConcat(arraySlice(splitByChar('\n', f), 2), ' '), '\s+', ' '))),
             arrayFilter(f -> f != '', splitByChar('\x01', replaceRegexpAll(FT, '(^|\n)([A-Za-z_])', '\x01\\2')))) AS features,
    arrayMap(l -> (splitByString('; ', l)[1], splitByString('; ', l)[2],
                   arraySlice(splitByString('; ', replaceRegexpOne(l, '\.$', '')), 3)),
             arrayFilter(l -> l != '', splitByChar('\n', DR))) AS cross_references,
    arrayDistinct(arrayMap(x -> toUInt32(x), extractAll(R, 'PubMed=(\d+)'))) AS pubmed_ids,
    R AS citations,
    seq AS sequence
FROM (SELECT *, trimBoth(splitByChar(';', AC)[1]) AS accession FROM table)
EOF
}

# up_load_flatfile <staging> <url> <expected entries>
up_load_flatfile() {
    local s="$1" url="$2" want="$3" e2t got
    e2t="$(bio_tool embl2tsv)"
    log "streaming $url ($want entries expected)"
    local CH_INSERT_ARGS=(--min_insert_block_size_rows 2000000 --min_insert_block_size_bytes 268435456
                          --max_insert_threads 1)
    up_stream "$url" | "$e2t" $UP_CODES 2> "$WORK_DIR/embl2tsv.log" \
        | ch_insert_local "$s" "$(up_proteins_select)" --input-format TSV --structure "$UP_STRUCTURE" \
        || die "the load of $url failed: $(cat "$WORK_DIR/embl2tsv.log")"
    got="$(grep -oE '^embl2tsv: [0-9]+ records' "$WORK_DIR/embl2tsv.log" | awk '{print $2}')"
    [ "$got" = "$want" ] || die "$url: the parser saw ${got:-no} records, the release notes say $want"
}

up_load_proteins() {
    if [ "${UP_FORCE:-0}" != 1 ] && up_have uniprot_proteins "$UP_RELEASE"; then
        log "uniprot_proteins: $UP_RELEASE is already loaded"; return 0
    fi
    local s n want=$((UP_SPROT_N + UP_TREMBL_N))
    s="$(create_staging uniprot_proteins)"
    up_load_flatfile "$s" "$UP_BASE/knowledgebase/complete/uniprot_sprot.dat.gz" "$UP_SPROT_N"
    up_load_flatfile "$s" "$UP_BASE/knowledgebase/complete/uniprot_trembl.dat.gz" "$UP_TREMBL_N"
    n="$(table_rows "$s")"
    [ "$n" = "$want" ] || die "uniprot_proteins: staged $n rows of $want; not swapping"
    replace_from_staging uniprot_proteins "$s"
    up_record uniprot_proteins "$want" "$n"
    log "uniprot_proteins: $n entries"
}

# idmapping_selected.tab: 22 tab-separated columns, multiple values joined with "; ". Read raw
# and positionally - the file has no header.
up_load_idmapping() {
    if [ "${UP_FORCE:-0}" != 1 ] && up_have uniprot_idmapping "$UP_RELEASE"; then
        log "uniprot_idmapping: $UP_RELEASE is already loaded"; return 0
    fi
    local s n i cols=""
    for i in $(seq 1 22); do cols="$cols${cols:+, }c$i String"; done
    s="$(create_staging uniprot_idmapping)"
    log "streaming idmapping_selected.tab.gz"
    local CH_INSERT_ARGS=(--min_insert_block_size_rows 5000000 --min_insert_block_size_bytes 268435456 --max_insert_threads 1)
    up_stream "$UP_BASE/knowledgebase/idmapping/idmapping_selected.tab.gz" \
        | ch_insert_local "$s" "
            SELECT
                c1 AS accession, c2 AS entry_name,
                splitByString('; ', c3) AS gene_ids, splitByString('; ', c4) AS refseq,
                splitByString('; ', c5) AS gi, splitByString('; ', c6) AS pdb, splitByString('; ', c7) AS go,
                c8 AS uniref100, c9 AS uniref90, c10 AS uniref50, c11 AS uniparc,
                splitByString('; ', c12) AS pir, toUInt32OrZero(c13) AS tax_id,
                splitByString('; ', c14) AS mim, splitByString('; ', c15) AS unigene,
                arrayMap(x -> toUInt32OrZero(x), splitByString('; ', c16)) AS pubmed_ids,
                splitByString('; ', c17) AS embl, splitByString('; ', c18) AS embl_cds,
                splitByString('; ', c19) AS ensembl, splitByString('; ', c20) AS ensembl_trs,
                splitByString('; ', c21) AS ensembl_pro,
                arrayMap(x -> toUInt32OrZero(x), splitByString('; ', c22)) AS additional_pubmed_ids
            FROM table" --input-format TSVRaw --structure "$cols" \
        || die "the idmapping load failed"
    n="$(table_rows "$s")"
    # One row per UniProtKB entry. The file is generated a little apart from the flat files, so it
    # is checked against the release's entry count within a tenth of a percent rather than exactly.
    local want=$((UP_SPROT_N + UP_TREMBL_N))
    [ "$(( (n > want ? n - want : want - n) * 1000 / want ))" -lt 1 ] \
        || die "uniprot_idmapping: $n rows for a release of $want entries; not swapping"
    replace_from_staging uniprot_idmapping "$s"
    up_record uniprot_idmapping "$want" "$n"
    log "uniprot_idmapping: $n entries"
}

# UniRef FASTA headers: >UniRef50_A0A5A9P0L4 Peptidase S41 n=1 Tax=Acidobacteriia bacterium TaxID=2026724 RepID=A0A5A9P0L4_9BACT
up_load_uniref() {
    if [ "${UP_FORCE:-0}" != 1 ] && up_have uniref_clusters "$UP_RELEASE"; then
        log "uniref_clusters: $UP_RELEASE is already loaded"; return 0
    fi
    local s n f2t level want total=0 got
    f2t="$(bio_tool fasta2tsv)"
    s="$(create_staging uniref_clusters)"
    local CH_INSERT_ARGS=(--min_insert_block_size_rows 2000000 --min_insert_block_size_bytes 268435456
                          --max_insert_threads 1)
    for level in 50 90 100; do
        want="$(eval echo "\$UP_UNIREF${level}_N")"
        log "streaming uniref$level.fasta.gz ($want clusters expected)"
        up_stream "$UP_BASE/uniref/uniref$level/uniref$level.fasta.gz" | "$f2t" 2> "$WORK_DIR/fasta2tsv.log" \
            | ch_insert_local "$s" "
                SELECT
                    toUInt8($level) AS identity,
                    id AS cluster_id,
                    trimBoth(extract(description, '^(.*?) n=\\d+ Tax=')) AS name,
                    toUInt32OrZero(extract(description, ' n=(\\d+) Tax=')) AS members,
                    trimBoth(extract(description, ' Tax=(.*?) TaxID=')) AS common_taxon,
                    toUInt32OrZero(extract(description, ' TaxID=(\\d+)')) AS common_tax_id,
                    extract(description, ' RepID=(\\S+)') AS representative,
                    toUInt32(length(seq)) AS length,
                    MD5(seq) AS sequence_md5,
                    seq AS sequence
                FROM table" --input-format TSV --structure 'id String, description String, seq String' \
            || die "the uniref$level load failed: $(cat "$WORK_DIR/fasta2tsv.log")"
        got="$(grep -oE '^fasta2tsv: [0-9]+ records' "$WORK_DIR/fasta2tsv.log" | awk '{print $2}')"
        [ "$got" = "$want" ] || die "uniref$level: ${got:-no} records read, the release notes say $want"
        total=$((total + want))
    done
    n="$(table_rows "$s")"
    [ "$n" = "$total" ] || die "uniref_clusters: staged $n rows of $total; not swapping"
    replace_from_staging uniref_clusters "$s"
    up_record uniref_clusters "$total" "$n"
    log "uniref_clusters: $n clusters"
}
