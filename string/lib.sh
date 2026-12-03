# STRING v12.0: protein-protein association networks for 12,535 organisms, from
# https://stringdb-downloads.org/download/ - a frozen, versioned release.
#
#   protein.links.full.v12.0.txt.gz            214 GB, all channels    -> string_links
#   protein.physical.links.full.v12.0.txt.gz    16 GB                  -> string_physical_links
#   protein.info.v12.0.txt.gz                  1.2 GB                  -> string_proteins
#   protein.sequences.v12.0.fa.gz               13 GB                  -> string_sequences
#   protein.aliases.v12.0.txt.gz               3.5 GB                  -> string_aliases
#   species.v12.0.txt                                                  -> string_species
#
# License: CC BY 4.0 (string-db.org/cgi/access: "freely available under a 'Creative Commons BY 4.0'
# license"). The server gives ~4.5 MB/s to this host, so the links file is a stream of about 13
# hours. It is made resumable: the stream is one record per line, the insert runs on one thread,
# so the staging table always holds an exact prefix of the file - a rerun counts those rows and
# skips that many records instead of starting again. The plain and detailed links files are subsets
# of the full one and are not read.

source "$REPO_ROOT/lib/bio/tools.sh"

ST_BASE="${ST_BASE:-https://stringdb-downloads.org/download}"
ST_PID="toUInt32OrZero(splitByChar('.', %s)[1])"

st_done() { [ "$(ch_query "SELECT count() FROM \`$DB\`.string_files FINAL WHERE file = '$1'")" != 0 ]; }

# st_load <file> <table> <records-per-line command> <structure> <select over table>
# The command turns the decompressed file into one record per line (header removed).
st_load() {
    local f="$1" t="$2" conv="$3" structure="$4" sel="$5" s bytes have got
    if st_done "$f" && [ "${ST_FORCE:-0}" != 1 ]; then log "$f is already loaded"; return 0; fi
    bytes="$(bio_head "$ST_BASE/$f")"; bytes="${bytes##*$'\t'}"
    s="${t}_staging"
    if table_exists "$s"; then
        have="$(table_rows "$s")"
        log "$f: resuming after $have records already staged"
    else
        create_staging "$t" "$s" >/dev/null
        have=0
    fi
    local CH_INSERT_ARGS=(--min_insert_block_size_rows 5000000 --min_insert_block_size_bytes 268435456 --max_insert_threads 1)
    curl -fsS -A "$BIO_UA" -w '%{stderr}bytes=%{size_download}\n' "$ST_BASE/$f" 2> "$WORK_DIR/$f.curl" \
        | { case "$f" in *.gz) pigz -dc ;; *) cat ;; esac; } | eval "$conv" | tail -n +$((have + 1)) \
        | ch_insert_local "$s" "$sel" --input-format "${ST_FORMAT:-TSVRaw}" --structure "$structure" \
        || die "$f: the stream broke after $(table_rows "$s") records; run again to resume"
    got="$(grep -o '^bytes=[0-9]*' "$WORK_DIR/$f.curl" | cut -d= -f2)"
    # A resumed run re-reads the file from the start, so the whole file must have come through.
    [ "$got" = "$bytes" ] || die "$f: received $got of $bytes bytes; run again to resume"
    replace_from_staging "$t" "$s"
    ch_query "INSERT INTO \`$DB\`.string_files VALUES ('$f', '$t', $bytes, $(table_rows "$t"), now())"
    log "$f: $(table_rows "$t") records"
}

st_run() {
    local p1 p2
    p1="$(printf "$ST_PID" protein1)"; p2="$(printf "$ST_PID" protein_id)"
    st_load species.v12.0.txt string_species "grep -v '^#'" \
        'tax_id String, string_type String, name String, official_name String, domain String' \
        "SELECT toUInt32(tax_id) AS tax_id, string_type, name, official_name, domain FROM table"
    st_load protein.info.v12.0.txt.gz string_proteins "grep -v '^#'" \
        'protein_id String, preferred_name String, size String, annotation String' \
        "SELECT $p2 AS tax_id, protein_id, preferred_name, toUInt32OrZero(size) AS size, annotation FROM table"
    st_load protein.aliases.v12.0.txt.gz string_aliases "grep -v '^#'" \
        'protein_id String, alias String, source String' \
        "SELECT $p2 AS tax_id, protein_id, alias, source FROM table"
    ST_FORMAT=TSV st_load protein.sequences.v12.0.fa.gz string_sequences "$(bio_tool fasta2tsv) 2>/dev/null" \
        'protein_id String, description String, seq String' \
        "SELECT $p2 AS tax_id, protein_id, MD5(seq) AS sequence_md5, seq AS sequence FROM table"
    st_load protein.physical.links.full.v12.0.txt.gz string_physical_links "tail -n +2 | tr ' ' '\\t'" \
        'protein1 String, protein2 String, homology UInt16, experiments UInt16, experiments_transferred UInt16, database UInt16, database_transferred UInt16, textmining UInt16, textmining_transferred UInt16, combined_score UInt16' \
        "SELECT $p1 AS tax_id, * FROM table"
    st_load protein.links.full.v12.0.txt.gz string_links "tail -n +2 | tr ' ' '\\t'" \
        'protein1 String, protein2 String, neighborhood UInt16, neighborhood_transferred UInt16, fusion UInt16, cooccurence UInt16, homology UInt16, coexpression UInt16, coexpression_transferred UInt16, experiments UInt16, experiments_transferred UInt16, database UInt16, database_transferred UInt16, textmining UInt16, textmining_transferred UInt16, combined_score UInt16' \
        "SELECT $p1 AS tax_id, * FROM table"
    log "done"
}
