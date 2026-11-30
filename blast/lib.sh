# NCBI BLAST databases, unpacked: https://ftp.ncbi.nlm.nih.gov/blast/db/
#
# Each database is published as one or more volumes, <db>.NNN.tar.gz, in BLAST's binary format,
# described by <db>-{nucl,prot}-metadata.json. Only NCBI's blastdbcmd (BLAST+) can read them. Per
# volume: download, unpack into RAM (/dev/shm - the root volume is the scarce resource here), and
# dump it twice:
#   blastdbcmd -outfmt '%o\t%a\t%T\t%t'  one line per defline - every member of a non-redundant entry
#   blastdbcmd -outfmt '%f'              FASTA, one record per entry, in OID order
# Record k of the FASTA is OID k, so the two passes join on the OID. Each volume is inserted into
# its own staging table, checked against `blastdbcmd -info`, and moved in; the ledger then makes the
# load resumable by volume.
#
# Public domain (NCBI policy). Which databases are loaded is BL_DBS: nt and nr and every database
# that is not a subset of them. Left out, because their sequences are entirely in another loaded
# database: core_nt and nt_euk / nt_prok / nt_viruses / nt_others (partitions of nt), and
# clustered_nr (cluster representatives of nr). Their metadata is still in blast_databases.

source "$REPO_ROOT/lib/bio/tools.sh"

BL_BASE="${BL_BASE:-https://ftp.ncbi.nlm.nih.gov/blast/db}"
BL_SKIP="${BL_SKIP:-core_nt nt_euk nt_prok nt_viruses nt_others clustered_nr}"
BL_SCRATCH="${BL_SCRATCH:-/dev/shm/datasets-blast}"
BL_SHARED="${BL_SHARED:-$WORK_DIR}"      # a multi-volume database's database-wide files: on disk

# bl_room <url> - dies unless the disk under $BL_SHARED has four times the archive's compressed size
# free: nr's first volume is 52.8 GB compressed and holds the whole database's indexes.
bl_room() {
    local len free
    len="$(curl -fsSI --max-time 120 -A "$BIO_UA" "$1" | tr -d '\r' | awk 'tolower($1) == "content-length:" {print $2}' | tail -1)"
    [ -n "$len" ] || die "no Content-Length for $1"
    free="$(df -B1 --output=avail "$BL_SHARED" | tail -1 | tr -d ' ')"
    [ "$free" -gt $((len * 4)) ] || die "$(basename "$1"): $((len >> 30)) GiB compressed, and only $((free >> 30)) GiB free under $BL_SHARED"
}

# bl_catalogue -> loads blast_databases; prints "<db>\t<molecule>" for every database
bl_catalogue() {
    local f db mol js
    for f in $(curl -fsS -A "$BIO_UA" "$BL_BASE/" | grep -oE 'href="[A-Za-z0-9_]+-(nucl|prot)-metadata\.json"' | cut -d'"' -f2 | sort -u); do
        db="${f%-*-metadata.json}"; mol="$(sed -E 's/.*-(nucl|prot)-metadata\.json/\1/' <<<"$f")"
        js="$(curl -fsS -A "$BIO_UA" "$BL_BASE/$f")" || die "could not fetch $f"
        case " $BL_SKIP " in *" $db "*) loaded=false ;; *) loaded=true ;; esac
        # The JSON goes in through input(), not as a literal: titles can hold backslashes and quotes.
        tr -d '\n' <<<"$js" | ch --query "INSERT INTO \`$DB\`.blast_databases
                  SELECT '$db', '$mol', JSONExtractString(j, 'description'),
                         JSONExtractUInt(j, 'number-of-sequences'), JSONExtractUInt(j, 'number-of-letters'),
                         JSONExtractUInt(j, 'bytes-total-compressed'), length(JSONExtractArrayRaw(j, 'files')),
                         parseDateTimeBestEffortOrZero(JSONExtractString(j, 'last-updated')), $loaded, now()
                  FROM input('j String') FORMAT JSONAsString" || die "could not record $db"
        printf '%s\t%s\n' "$db" "$mol"
    done
}

# bl_volume <db> <molecule> <volume url> <db updated epoch>
bl_volume() {
    local db="$1" mol="$2" url="$3" updated="$4" vol dir n_info s n
    vol="$(basename "$url" .tar.gz)"
    dir="$BL_SCRATCH/$vol"; rm -rf "$dir"; mkdir -p "$dir"
    # The volume's own files are named after the one .nin/.pin in it - usually <vol>, but not always:
    # human_genome.01 holds GCF_000001405.39_top_level.01.*. Everything else in the archive belongs to
    # the whole database: a multi-volume database ships its alias, its v5 LMDB indexes (.ndb .nos .not
    # .ntf .nto) and the taxonomy database in its first volume only, and a v5 volume opened without
    # them fails with "Database memory map file error". Those files are collected per database and
    # linked into every volume; if a resumed run starts after the first volume, they are fetched from
    # it again. Opened this way a volume still numbers its OIDs from 0 and its taxids line up (checked
    # on Betacoronavirus.01 against the organism in each title).
    #
    # The database-wide files live on disk, not in $BL_SCRATCH: nr's first volume is 52.8 GB
    # compressed, and unpacking it into /dev/shm hit the tmpfs quota. So a first volume is unpacked
    # on disk and its own files moved to $BL_SCRATCH afterwards.
    local inner shared="$BL_SHARED/shared-$db" f first="" unpack own sfx
    if [ "$vol" != "$db" ]; then
        sfx="${vol##*.}"; first="${vol%.*}.$(printf '%0*d' "${#sfx}" 0)"   # <db>.00, or nr.000
        mkdir -p "$shared"
    fi
    if [ -n "$first" ] && [ "$vol" = "$first" ]; then
        bl_room "$url"
        unpack="$shared.unpack"; rm -rf "$unpack"; mkdir -p "$unpack"
        bio_stream "$url" | tar -xz -C "$unpack" || { rm -rf "$unpack" "$dir"; die "$vol: download failed"; }
        # The volume's own files (one .nin/.pin and its siblings) to $BL_SCRATCH, the rest to $shared.

        own="$(find "$unpack" -maxdepth 1 -type f -name '*.[np]in' -printf '%f\n')"
        [ "$(grep -c . <<<"$own")" = 1 ] || die "$vol: expected one .nin or .pin, found: $(tr '\n' ' ' <<<"$own")"
        find "$unpack" -maxdepth 1 -type f -name "${own%.?in}.*" -exec mv -t "$dir" {} +
        find "$unpack" -maxdepth 1 -type f -exec mv -f -t "$shared" {} +
        rmdir "$unpack"
    else
        bio_stream "$url" | tar -xz -C "$dir" || { rm -rf "$dir"; die "$vol: download failed"; }
    fi
    inner="$(find "$dir" -maxdepth 1 -type f -name '*.[np]in' -printf '%f\n')"
    [ -n "$inner" ] && [ "$(grep -c . <<<"$inner")" = 1 ] || die "$vol: expected one .nin or .pin, found: $(tr '\n' ' ' <<<"$inner")"
    inner="${inner%.?in}"
    if [ -n "$first" ]; then
        find "$dir" -maxdepth 1 -type f ! -name "$inner.*" -exec mv -f -t "$shared" {} +
        for f in "$shared"/*; do [ -e "$f" ] && ln -sf "$f" "$dir/"; done
        if ! blastdbcmd -db "$dir/$inner" -info >/dev/null 2>&1; then
            [ -z "$(find "$shared" -maxdepth 1 -name '*.[np]al' -print -quit)" ] \
                || die "$vol: blastdbcmd cannot open it, even with the database-wide files"
            bl_room "${url%/*}/$first.tar.gz"
            unpack="$shared.unpack"; rm -rf "$unpack"; mkdir -p "$unpack"
            bio_stream "${url%/*}/$first.tar.gz" | tar -xz -C "$unpack" \
                || die "$vol: could not fetch the database-wide files from $first"
            own="$(find "$unpack" -maxdepth 1 -type f -name '*.[np]in' -printf '%f\n')"
            [ -z "$own" ] || find "$unpack" -maxdepth 1 -type f -name "${own%.?in}.*" -delete
            find "$unpack" -maxdepth 1 -type f -exec mv -f -t "$shared" {} +
            rm -rf "$unpack"
            for f in "$shared"/*; do ln -sf "$f" "$dir/"; done
            blastdbcmd -db "$dir/$inner" -info >/dev/null || die "$vol: blastdbcmd cannot open it with $first's database-wide files"
        fi
    fi
    n_info="$(blastdbcmd -db "$dir/$inner" -info | grep -oE '^\s*[0-9,]+ sequences' | tr -dc 0-9)"
    [ -n "$n_info" ] || die "$vol: blastdbcmd -info gave no sequence count"
    blastdbcmd -db "$dir/$inner" -entry all -outfmt $'%o\t%a\t%T\t%t' > "$dir/deflines.tsv" || die "$vol: defline dump failed"
    blastdbcmd -db "$dir/$inner" -entry all -outfmt '%f' | "$(bio_tool fasta2tsv)" 2>/dev/null > "$dir/seqs.tsv" || die "$vol: sequence dump failed"
    rm -f "$dir/$inner".*        # the database files; the dumps are what is read now
    s="$(create_staging blast_sequences "blast_sequences_stage")"
    local CH_INSERT_ARGS=(--min_insert_block_size_bytes 268435456 --max_insert_threads 1)
    # Record k of the FASTA is OID k: numbered by an ordered, single-threaded read. Blocks are capped
    # at 64 MB: nt holds whole chromosomes (nt.003: 5,000 sequences in 12 GB, the longest 97 Mbp), and
    # a default 65,409-row block made the writer allocate 16 GiB at once and lose to the memory limit.
    ch_insert_local "$s" "
        SELECT '$db' AS db, '$vol' AS volume, toUInt32(f.oid) AS oid, '$mol' AS molecule,
               d.accessions AS accessions, d.tax_ids AS tax_ids, d.titles AS titles,
               toUInt32(length(f.seq)) AS length, MD5(f.seq) AS sequence_md5, f.seq AS sequence
        FROM (SELECT rowNumberInAllBlocks() AS oid, seq FROM file('$dir/seqs.tsv', TSV, 'id String, description String, seq String')) AS f
        LEFT JOIN (SELECT toUInt64(c1) AS oid, groupArray(c2) AS accessions, groupArray(toUInt32OrZero(c3)) AS tax_ids, groupArray(c4) AS titles
                   FROM file('$dir/deflines.tsv', TSVRaw, 'c1 String, c2 String, c3 String, c4 String') GROUP BY oid) AS d
            ON d.oid = f.oid
        SETTINGS max_threads = 1, input_format_parallel_parsing = 0, join_use_nulls = 0,
                 max_block_size = 1024, input_format_max_block_size_bytes = 67108864" \
        || die "$vol: the insert failed"
    rm -rf "$dir"
    n="$(table_rows "$s")"
    [ "$n" = "$n_info" ] || die "$vol: staged $n entries, blastdbcmd -info says $n_info"
    [ "$(ch_query "SELECT countIf(empty(accessions)) FROM \`$DB\`.\`$s\`")" = 0 ] || die "$vol: entries without deflines - the OID numbering is off"
    bio_clear_unit blast_sequences "db = '$db' AND volume = '$vol'"
    append_from_staging blast_sequences "$s"
    ch_query "INSERT INTO \`$DB\`.blast_volumes VALUES ('$db', '$vol', toDateTime($updated), $n, now())"
    log "$vol: $n entries"
}

bl_run() {
    local cat db mol js updated url
    mkdir -p "$BL_SCRATCH"
    cat="$(bl_catalogue)"
    while IFS=$'\t' read -r db mol; do
        case " $BL_SKIP " in *" $db "*) continue ;; esac
        [ -z "${BL_ONLY:-}" ] || case " $BL_ONLY " in *" $db "*) ;; *) continue ;; esac
        js="$(curl -fsS -A "$BIO_UA" "$BL_BASE/$db-$mol-metadata.json")"
        updated="$(date -u -d "$(grep -oE '"last-updated": *"[^"]+"' <<<"$js" | cut -d'"' -f4)" +%s)"
        if [ -n "$(ch_query "SELECT 1 FROM \`$DB\`.blast_volumes FINAL WHERE db = '$db' AND db_updated != toDateTime($updated) LIMIT 1")" ]; then
            warn "$db has been updated since it was loaded; reloading a database is not automated - its old volumes stay"
            continue
        fi
        for url in $(grep -oE '"ftp://[^"]+\.tar\.gz"' <<<"$js" | tr -d '"' | sed 's#^ftp://#https://#'); do
            [ "$(ch_query "SELECT count() FROM \`$DB\`.blast_volumes FINAL WHERE db = '$db' AND volume = '$(basename "$url" .tar.gz)'")" = 0 ] || continue
            bl_volume "$db" "$mol" "$url" "$updated"
        done
        rm -rf "$BL_SHARED/shared-$db"
    done <<<"$cat"
    rm -rf "$BL_SCRATCH"
    log "done"
}
