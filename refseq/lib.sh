# RefSeq: NCBI's curated, non-redundant reference sequences - every genome, transcript and protein -
# parsed from the release flat files at https://ftp.ncbi.nlm.nih.gov/refseq/release/complete/:
#
#   complete.<n>.genomic.gbff.gz, complete.wgs_mstr.gbff.gz      -> refseq_genomic   (~673 GB)
#   complete.<n>.rna.gbff.gz                                      -> refseq_rna       (~50 GB)
#   complete.<n>.protein.gpff.gz, complete.wp_protein.<n>.protein.gpff.gz -> refseq_protein
#
# The same GenBank flat-file format as the GenBank release, so the same parser (lib/bio/gbk2tsv)
# and SELECT (lib/bio/gbk.sh). The .fna/.faa FASTA and .bna ASN.1 files hold the same records and
# are not read. Public domain (NCBI policy). A release every two months (RELEASE_NUMBER); the
# per-molecule totals in release-statistics/ are what the monitor checks the tables against.
#
# Like genbank: no staging, ReplacingMergeTree tables, a file retried whole on failure and
# recorded in the ledger once the rows it inserted equal the records the parser counted.

source "$REPO_ROOT/lib/bio/tools.sh"
source "$REPO_ROOT/lib/bio/gbk.sh"

RS_BASE="${RS_BASE:-https://ftp.ncbi.nlm.nih.gov/refseq/release}"
RS_JOBS="${RS_JOBS:-2}"

rs_release() { curl -fsS -A "$BIO_UA" "$RS_BASE/RELEASE_NUMBER" | tr -d ' \r\n'; }

# rs_files -> "<file>\t<table>" for every flat file of the release
rs_files() {
    local l
    l="$(curl -fsS -A "$BIO_UA" "$RS_BASE/complete/" | grep -oE 'href="complete\.[^"]+\.(gbff|gpff)\.gz"' | cut -d'"' -f2 | sort -u)"
    [ "$(grep -c . <<<"$l")" -gt 4000 ] || die "the listing has only $(grep -c . <<<"$l") flat files"
    awk '{ t = /\.genomic\.gbff\.gz$|wgs_mstr\.gbff\.gz$/ ? "refseq_genomic" : /\.rna\.gbff\.gz$/ ? "refseq_rna" : /\.gpff\.gz$/ ? "refseq_protein" : "";
           if (t != "") print $0 "\t" t }' <<<"$l"
}

rs_load_file() {
    local f="$1" t="$2" release="$3" qid rec got try g2t
    g2t="$(bio_tool gbk2tsv)"
    local CH_INSERT_ARGS=(--min_insert_block_size_rows 1000000 --min_insert_block_size_bytes 1000000000
                          --max_insert_threads 2)
    for try in 1 2 3; do
        qid="refseq-$release-$f-$try-$BASHPID"
        if curl -fsS -A "$BIO_UA" "$RS_BASE/complete/$f" | pigz -dc | "$g2t" $GBK_KEYWORDS 2> "$WORK_DIR/$f.log" \
             | INSERT_QUERY_ID="$qid" ch_insert_local "$t" "$(gbk_select)" --input-format TSV --structure "$GBK_STRUCTURE"; then
            rec="$(grep -oE '^gbk2tsv: [0-9]+ records' "$WORK_DIR/$f.log" | awk '{print $2}')"
            got="$(inserted_rows "$qid")"
            [ -n "$rec" ] && [ "$got" = "$rec" ] && break
            warn "$f: attempt $try inserted $got rows, the parser read ${rec:-?} records"
        else
            warn "$f: attempt $try failed: $(tr '\n' ' ' < "$WORK_DIR/$f.log" | cut -c1-300)"
        fi
        [ "$try" -lt 3 ] || return 1
        sleep 60
    done
    rm -f "$WORK_DIR/$f.log"
    ch_query "INSERT INTO \`$DB\`.refseq_files VALUES ($release, '$f', '$t', $rec, now())"
    log "$f: $rec records into $t"
}

rs_run() {
    local release list have pending f t failed=0
    release="$(rs_release)"; [ -n "$release" ] || die "could not read RELEASE_NUMBER"
    if [ -n "$(ch_query "SELECT release FROM \`$DB\`.refseq_files FINAL WHERE release != $release LIMIT 1")" ]; then
        die "the tables hold another RefSeq release; loading $release on top needs them emptied first (not automated)"
    fi
    list="$(rs_files)"
    have="$(ch_query "SELECT file FROM \`$DB\`.refseq_files FINAL WHERE release = $release")"
    pending="$(awk -F'\t' 'NR == FNR { h[$1] = 1; next } !($1 in h)' <(echo "$have") <(echo "$list"))"
    log "release $release: $(grep -c . <<<"$list") files, $(grep -c . <<<"$pending") pending, $RS_JOBS at a time"
    [ -n "$pending" ] || { log "nothing pending"; return 0; }
    bio_tool gbk2tsv >/dev/null
    while IFS=$'\t' read -r f t; do
        while [ "$(jobs -rp | wc -l)" -ge "$RS_JOBS" ]; do wait -n || failed=$((failed + 1)); done
        [ "$failed" -lt 10 ] || die "$failed files failed; stopping"
        rs_load_file "$f" "$t" "$release" &
    done <<<"$pending"
    while [ "$(jobs -rp | wc -l)" -gt 0 ]; do wait -n || failed=$((failed + 1)); done
    [ "$failed" = 0 ] || die "$failed file(s) failed; the ledger has the rest, re-run to continue"
    log "done: release $release"
}
