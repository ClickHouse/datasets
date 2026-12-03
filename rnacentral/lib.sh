# RNAcentral: non-coding RNA sequences and their cross-references, from
# https://ftp.ebi.ac.uk/pub/databases/RNAcentral/current_release/
#
#   sequences/rnacentral_active.fasta.gz     ~11 GB
#   sequences/rnacentral_inactive.fasta.gz   ~1.4 GB
#   id_mapping/id_mapping.tsv.gz             ~2.7 GB, CRLF line endings
#
# License: "All RNAcentral data are freely available under the Creative Commons Zero license
# (CC0)". Releases come a few times a year; release_notes.txt names the release and gives the
# sequence and cross-reference counts, which the loads are checked against. ftp.ebi.ac.uk serves
# about 1 MB/s per connection to this host, so a load takes hours; it streams, one file at a time.

source "$REPO_ROOT/lib/bio/tools.sh"

RC_BASE="${RC_BASE:-https://ftp.ebi.ac.uk/pub/databases/RNAcentral/current_release}"

rc_notes() {
    local t
    t="$(curl -fsS --max-time 120 "$RC_BASE/release_notes.txt" | tr -d '\r' | tr '\n' ' ')" || die "no release notes"
    RC_RELEASE="$(grep -oE 'RNAcentral Release [0-9]+' <<<"$t" | awk '{print $3}')"
    RC_SEQS="$(grep -oE '[0-9,]+ unique RNA sequences' <<<"$t" | awk '{print $1}' | tr -d ,)"
    RC_XREFS="$(grep -oE 'with [0-9,]+ cross-references' <<<"$t" | awk '{print $2}' | tr -d ,)"
    [ -n "$RC_RELEASE" ] && [ -n "$RC_SEQS" ] && [ -n "$RC_XREFS" ] || die "could not read release_notes.txt"
    log "RNAcentral release $RC_RELEASE: $RC_SEQS sequences, $RC_XREFS cross-references"
}

rc_have() { [ "$(ch_query "SELECT count() FROM \`$DB\`.rnacentral_releases FINAL WHERE table_name = '$1' AND release = $RC_RELEASE")" != 0 ]; }

rc_load_sequences() {
    rc_have rnacentral_sequences && [ "${RC_FORCE:-0}" != 1 ] && { log "sequences: release $RC_RELEASE is loaded"; return 0; }
    local s f2t kind active rec n all_n=0
    f2t="$(bio_tool fasta2tsv)"
    s="$(create_staging rnacentral_sequences)"
    local CH_INSERT_ARGS=(--min_insert_block_size_rows 5000000 --min_insert_block_size_bytes 268435456 --max_insert_threads 1)
    for kind in active inactive; do
        [ "$kind" = active ] && active=true || active=false
        log "streaming rnacentral_$kind.fasta.gz"
        bio_stream "$RC_BASE/sequences/rnacentral_$kind.fasta.gz" | pigz -dc | "$f2t" 2> "$WORK_DIR/f2t.$kind" \
            | ch_insert_local "$s" "SELECT id AS urs, $active AS active, description, toUInt32(length(seq)) AS length,
                                           MD5(seq) AS sequence_md5, seq AS sequence FROM table" \
                  --input-format TSV --structure 'id String, description String, seq String' \
            || die "the $kind sequences failed: $(cat "$WORK_DIR/f2t.$kind")"
        rec="$(grep -oE '^fasta2tsv: [0-9]+ records' "$WORK_DIR/f2t.$kind" | awk '{print $2}')"
        log "$kind: $rec sequences"
        all_n=$((all_n + rec))
    done
    # The release notes' "unique RNA sequences" counts active and inactive together, and not
    # exactly: release 28 says 61,026,481, the two files hold 48,053,536 + 12,972,932 = 61,026,468.
    [ "$(( (all_n > RC_SEQS ? all_n - RC_SEQS : RC_SEQS - all_n) * 10000 / RC_SEQS ))" -lt 1 ] \
        || die "the FASTA files have $all_n sequences, the release notes say $RC_SEQS"
    n="$(table_rows "$s")"
    [ "$n" = "$all_n" ] || die "staged $n of the $all_n sequences parsed"
    replace_from_staging rnacentral_sequences "$s"
    ch_query "INSERT INTO \`$DB\`.rnacentral_releases VALUES ('rnacentral_sequences', $RC_RELEASE, $RC_SEQS, $n, now())"
}

rc_load_xrefs() {
    rc_have rnacentral_xrefs && [ "${RC_FORCE:-0}" != 1 ] && { log "xrefs: release $RC_RELEASE is loaded"; return 0; }
    local s n
    s="$(create_staging rnacentral_xrefs)"
    log "streaming id_mapping.tsv.gz"
    local CH_INSERT_ARGS=(--min_insert_block_size_rows 10000000 --min_insert_block_size_bytes 268435456 --max_insert_threads 1)
    bio_stream "$RC_BASE/id_mapping/id_mapping.tsv.gz" | pigz -dc \
        | ch_insert_local "$s" "SELECT urs, database, external_id, toUInt32OrZero(tax_id) AS tax_id, rna_type, gene FROM table" \
              --input-format TSVRaw --input_format_tsv_crlf_end_of_line 1 \
              --structure 'urs String, database String, external_id String, tax_id String, rna_type String, gene String' \
        || die "the id mapping failed"
    n="$(table_rows "$s")"
    # The notes count cross-references to expert databases; id_mapping has one row per such
    # record, so the two agree within a small margin rather than exactly.
    [ "$(( (n > RC_XREFS ? n - RC_XREFS : RC_XREFS - n) * 100 / RC_XREFS ))" -lt 2 ] \
        || die "id_mapping has $n rows, the release notes say $RC_XREFS cross-references"
    replace_from_staging rnacentral_xrefs "$s"
    ch_query "INSERT INTO \`$DB\`.rnacentral_releases VALUES ('rnacentral_xrefs', $RC_RELEASE, $RC_XREFS, $n, now())"
    log "xrefs: $n rows"
}
