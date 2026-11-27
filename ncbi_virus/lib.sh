# NCBI Virus: every viral nucleotide sequence in GenBank and RefSeq, with metadata.
#
# Two files under https://ftp.ncbi.nlm.nih.gov/genomes/Viruses/, both rebuilt by NCBI about daily:
#
#   AllNuclMetadata/AllNuclMetadata.csv.zst   ~200 MB, ~15.2 M rows, one per sequence, 23 columns
#   AllNucleotide/AllNucleotide.fa.zst        ~6.2 GB (279 GiB of FASTA), header = bare accession
#
# These are the bulk form of what https://www.ncbi.nlm.nih.gov/labs/virus/ shows, and NCBI points
# bulk users at them rather than at the Datasets API (which pages JSON 1,000 records at a time).
# NCBI places no restrictions on the use or redistribution of the data.
#
# The two are joined on the accession in clickhouse-local: the FASTA streams through fasta2tsv on
# the left, the metadata is the hash table on the right. A FULL join, because the files are
# refreshed on different days - the FASTA usually has a few thousand sequences released after the
# metadata was written, and those are kept with empty metadata rather than dropped.
#
# The whole table is replaced on every load. Records are revised (accession.version moves on) and
# suppressed, so appending would keep sequences NCBI no longer serves.

NV_BASE="${NV_BASE:-https://ftp.ncbi.nlm.nih.gov/genomes/Viruses}"
NV_FASTA_URL="$NV_BASE/AllNucleotide/AllNucleotide.fa.zst"
NV_META_URL="$NV_BASE/AllNuclMetadata/AllNuclMetadata.csv.zst"

source "$REPO_ROOT/lib/bio/tools.sh"

# The CSV, positionally: its header starts with '#Accession', and CSVWithNames matches by name and
# fills a missing column with defaults in silence (see the loader traps), so the header is skipped
# and the columns are named here, in the order NCBI documents them. The monitor checks that the
# columns hold what their names say.
NV_META_STRUCTURE="accession String, sra String, submitters String, release_date String,
    strain String, isolate String, species String, genus String, family String,
    molecule_type String, length String, sequence_type String, completeness String,
    genotype String, segment String, publications String, geo_location String, usa String,
    host String, isolation_source String, collection_date String, biosample String, title String"
NV_META_HEADER='#Accession,SRA_Accession,Submitters,Release_Date,Strain,Isolate,Species,Genus,Family,Molecule_type,Length,Sequence_Type,Nuc_Completeness,Genotype,Segment,Publications,Geo_Location,USA,Host,Isolation_Source,Collection_Date,BioSample,GenBank_Title'

# nv_have <fasta epoch> <meta epoch> -> 0 if that pair is already loaded
nv_have() {
    [ "$(ch_query "SELECT count() FROM \`$DB\`.ncbi_virus_snapshots FINAL
                   WHERE fasta_modified = toDateTime($1) AND metadata_modified = toDateTime($2)")" != 0 ]
}

nv_select() {
    local meta="$1"
    cat <<EOF
SELECT
    if(s.id != '', s.id, m.accession) AS accession,
    m.sequence_type AS sequence_type,
    m.family AS family,
    m.genus AS genus,
    m.species AS species,
    m.molecule_type AS molecule_type,
    m.completeness AS completeness,
    if(m.length != '', toUInt32OrZero(m.length), toUInt32(length(s.seq))) AS length,
    m.strain AS strain,
    m.isolate AS isolate,
    m.genotype AS genotype,
    m.segment AS segment,
    m.host AS host,
    m.isolation_source AS isolation_source,
    m.geo_location AS geo_location,
    trimBoth(splitByChar(':', m.geo_location)[1]) AS country,
    m.usa AS usa_state,
    m.collection_date AS collection_date_text,
    if(match(m.collection_date, '^[0-9]{4}-[0-9]{2}-[0-9]{2}\$'), toDate32OrNull(m.collection_date), NULL) AS collection_date,
    if(match(m.collection_date, '^[0-9]{4}'), toUInt16OrNull(substring(m.collection_date, 1, 4)), NULL) AS collection_year,
    toDate32OrNull(m.release_date) AS release_date,
    m.submitters AS submitters,
    toUInt16OrZero(m.publications) AS publications,
    arrayFilter(x -> x != '', arrayMap(x -> trimBoth(x), splitByChar(',', m.sra))) AS sra_accessions,
    m.biosample AS biosample,
    m.title AS title,
    s.seq AS sequence,
    MD5(upper(s.seq)) AS sequence_md5
FROM table AS s
FULL OUTER JOIN (SELECT * FROM file('$meta', CSV, '$(tr -s ' \n' ' ' <<<"$NV_META_STRUCTURE")')) AS m
    ON m.accession = s.id
SETTINGS input_format_csv_skip_first_lines = 1, join_use_nulls = 0
EOF
}

nv_run() {
    local fh mh fasta_epoch fasta_bytes meta_epoch meta_bytes dir fa meta s n fasta_n meta_n
    fh="$(bio_head "$NV_FASTA_URL")"; mh="$(bio_head "$NV_META_URL")"
    fasta_epoch="${fh%%$'\t'*}"; fasta_bytes="${fh##*$'\t'}"
    meta_epoch="${mh%%$'\t'*}"; meta_bytes="${mh##*$'\t'}"
    if [ "${NV_FORCE:-0}" != 1 ] && nv_have "$fasta_epoch" "$meta_epoch"; then
        log "the FASTA of $(date -u -d "@$fasta_epoch" +%F) and metadata of $(date -u -d "@$meta_epoch" +%F) are already loaded"
        return 0
    fi

    # Both files stay compressed on disk; ClickHouse reads .zst itself. Writing the 1.5 GB of
    # decompressed metadata out first stalled for minutes in the kernel's dirty-page throttling
    # on 2026-11-27, with other loaders saturating the root volume.
    dir="$WORK_DIR/download"; fa="$dir/AllNucleotide.fa.zst"; meta="$dir/AllNuclMetadata.$meta_epoch.csv.zst"
    # A file left by an earlier run belongs to an earlier publication when the size differs;
    # bio_download only resumes, so clear it first.
    [ ! -f "$fa" ] || [ "$(stat -c %s "$fa")" = "$fasta_bytes" ] || rm -f "$fa"
    log "downloading the metadata ($meta_bytes bytes) and the FASTA ($fasta_bytes bytes)"
    bio_download "$NV_META_URL" "$meta" "$meta_bytes"
    local header
    header="$(clickhouse local --query "SELECT line FROM file('$meta', LineAsString) LIMIT 1")"
    [ "$(tr -d '\r' <<<"$header")" = "$NV_META_HEADER" ] \
        || die "AllNuclMetadata.csv has a new header; the positional structure would misread it: $header"
    meta_n="$(clickhouse local --query "SELECT count() FROM file('$meta', CSV, '$(tr -s ' \n' ' ' <<<"$NV_META_STRUCTURE")')
                                        SETTINGS input_format_csv_skip_first_lines = 1")"
    log "metadata: $meta_n rows"
    [ "$meta_n" -gt 10000000 ] || die "the metadata has only $meta_n rows"
    bio_download "$NV_FASTA_URL" "$fa" "$fasta_bytes"

    local f2t; f2t="$(bio_tool fasta2tsv)"
    s="$(create_staging ncbi_virus)"
    log "loading into $s"
    # Large insert blocks: rows here average 20 KB, and the default 256 MB block would leave over a
    # thousand parts for the merge before the swap.
    local CH_INSERT_ARGS=(--min_insert_block_size_rows 100000000 --min_insert_block_size_bytes 4000000000
                          --max_insert_threads 4)
    zstd -dc "$fa" | "$f2t" 2> "$WORK_DIR/fasta2tsv.log" \
        | ch_insert_local "$s" "$(nv_select "$meta")" \
              --input-format TSV --structure 'id String, description String, seq String' \
        || die "the load failed; $s is left for inspection"
    fasta_n="$(grep -o '^fasta2tsv: [0-9]* records' "$WORK_DIR/fasta2tsv.log" | awk '{print $2}')"
    [ -n "$fasta_n" ] || die "fasta2tsv did not finish: $(cat "$WORK_DIR/fasta2tsv.log")"
    n="$(table_rows "$s")"
    log "staged $n rows from $fasta_n sequences and $meta_n metadata rows"
    # A FULL join yields at least the larger side and at most the sum; anything else is a bad join.
    [ "$n" -ge "$fasta_n" ] && [ "$n" -ge "$meta_n" ] && [ "$n" -le $((fasta_n + meta_n)) ] \
        || die "$n rows staged from $fasta_n sequences and $meta_n metadata rows; not swapping"

    replace_from_staging ncbi_virus "$s"
    ch_query "INSERT INTO \`$DB\`.ncbi_virus_snapshots VALUES
              (toDateTime($fasta_epoch), toDateTime($meta_epoch), $fasta_bytes, $fasta_n, $meta_n, $n, now())"
    rm -f "$fa" "$meta"
    log "done: $n sequences"
}
