# GenBank: every record of the GenBank release, parsed from the flat files at
# https://ftp.ncbi.nlm.nih.gov/genbank/ - ~9,600 gzipped files (gb<division><n>.seq.gz), 3.7 TiB.
#
# Public domain (NCBI places no restrictions on use or redistribution; submitters may claim IP in
# some sequences, the patent division (PAT) above all). The release comes every two months
# (GB_Release_Number); daily incremental files exist but are not applied - a release is loaded whole.
#
# How: each file streams curl | pigz | lib/bio/gbk2tsv | clickhouse-local (lib/bio/gbk.sh's SELECT)
# straight into genbank_records, GB_JOBS files at a time (three: NCBI asks for no more than three
# connections). No staging table: with ~9,600 files, moving staged parts would cost more than the
# load - on this disk a move copies every file of every part. Instead the table is a
# ReplacingMergeTree on its whole sort key, so a file that fails halfway is loaded again from the
# start and its first attempt's rows collapse with the second's. A file is recorded in the ledger
# only after its rows have been checked against the record and base counts in its own header.

source "$REPO_ROOT/lib/bio/tools.sh"
source "$REPO_ROOT/lib/bio/gbk.sh"

GB_BASE="${GB_BASE:-https://ftp.ncbi.nlm.nih.gov/genbank}"
GB_JOBS="${GB_JOBS:-3}"

gb_release() { curl -fsS -A "$BIO_UA" "$GB_BASE/GB_Release_Number" | tr -d ' \r\n'; }

# gb_files -> every release flat file, from the directory listing (dies on a short listing)
gb_files() {
    local l
    l="$(curl -fsS -A "$BIO_UA" "$GB_BASE/" | grep -oE 'href="gb[a-z]+[0-9]+\.seq\.gz"' | cut -d'"' -f2 | sort -u)"
    [ "$(grep -c . <<<"$l")" -gt 5000 ] || die "the listing has only $(grep -c . <<<"$l") release files"
    echo "$l"
}

# gb_header <file> -> "<loci>\t<bases>" from the file's own header, read with a small range request
gb_header() {
    local h
    h="$(curl -fsS -A "$BIO_UA" -r 0-65535 "$GB_BASE/$1" | zcat 2>/dev/null | head -12 | grep -E 'loci, +[0-9]+ bases')" || true
    [ -n "$h" ] || return 1
    printf '%s\t%s\n' "$(awk '{print $1}' <<<"$h")" "$(awk '{print $3}' <<<"$h")"
}

# gb_load_file <file> <release> - one file, up to three attempts; records it in the ledger
gb_load_file() {
    local f="$1" release="$2" hdr want_n want_b qid got bases try g2t div
    g2t="$(bio_tool gbk2tsv)"
    hdr="$(gb_header "$f")" || { warn "$f: no header line"; return 1; }
    want_n="${hdr%%$'\t'*}"; want_b="${hdr##*$'\t'}"
    local CH_INSERT_ARGS=(--min_insert_block_size_rows 1000000 --min_insert_block_size_bytes 1000000000
                          --max_insert_threads 2)
    for try in 1 2 3; do
        qid="genbank-$release-$f-$try-$BASHPID"
        if curl -fsS -A "$BIO_UA" "$GB_BASE/$f" | pigz -dc | "$g2t" $GBK_KEYWORDS 2> "$WORK_DIR/$f.log" \
             | INSERT_QUERY_ID="$qid" ch_insert_local genbank_records "$(gbk_select)" \
                   --input-format TSV --structure "$GBK_STRUCTURE"; then
            got="$(inserted_rows "$qid")"
            [ "$got" = "$want_n" ] && break
            warn "$f: attempt $try inserted $got records, its header says $want_n"
        else
            warn "$f: attempt $try failed: $(tr '\n' ' ' < "$WORK_DIR/$f.log" | cut -c1-300)"
        fi
        [ "$try" -lt 3 ] || return 1
        sleep 60
    done
    div="$(sed -E 's/^gb([a-z]+)[0-9]+\.seq\.gz$/\1/' <<<"$f" | tr a-z A-Z)"
    rm -f "$WORK_DIR/$f.log"
    ch_query "INSERT INTO \`$DB\`.genbank_files VALUES ('$release', '$f', '$div', $want_n, $want_b, now())"
    log "$f: $want_n records"
}

gb_run() {
    local release files have pending f failed=0
    release="$(gb_release)"; [ -n "$release" ] || die "could not read GB_Release_Number"
    if [ -n "$(ch_query "SELECT release FROM \`$DB\`.genbank_files FINAL WHERE release != '$release' LIMIT 1")" ]; then
        die "genbank_records holds release $(ch_query "SELECT any(release) FROM \`$DB\`.genbank_files"); loading $release on top needs the table emptied first (not automated)"
    fi
    files="$(gb_files)"
    have="$(ch_query "SELECT file FROM \`$DB\`.genbank_files FINAL WHERE release = '$release'")"
    pending="$(comm -23 <(sort <<<"$files") <(sort <<<"$have"))"
    log "release $release: $(grep -c . <<<"$files") files, $(grep -c . <<<"$pending") pending, $GB_JOBS at a time"
    [ -n "$pending" ] || { log "nothing pending"; return 0; }
    bio_tool gbk2tsv >/dev/null
    for f in $pending; do
        while [ "$(jobs -rp | wc -l)" -ge "$GB_JOBS" ]; do wait -n || failed=$((failed + 1)); done
        # A source that refuses everything must stop the run, not turn every file into a warning.
        [ "$failed" -lt 10 ] || die "$failed files failed; stopping (see the warnings above)"
        gb_load_file "$f" "$release" &
    done
    while [ "$(jobs -rp | wc -l)" -gt 0 ]; do wait -n || failed=$((failed + 1)); done
    [ "$failed" = 0 ] || die "$failed file(s) failed; the ledger has the rest, re-run to continue"
    log "done: release $release"
}
