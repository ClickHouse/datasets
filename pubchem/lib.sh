# PubChem: NIH's open chemistry database, which is the whole of chemistry this collection has.
#
# https://ftp.ncbi.nlm.nih.gov/pubchem/ - flat TSVs and one zip tree, about 34 GB compressed,
# public domain as a work of the United States government. 120-odd million compounds, 300
# million substance records, 1.7 million assays and the measurements in them.
#
# ## Compounds are assembled from seven files, by merge and not by join
#
# PubChem does not publish one compound table. It publishes CID-SMILES, CID-Title, CID-IUPAC,
# CID-InChI-Key, CID-Mass, CID-Parent and CID-Date, each sorted by CID, each holding one or two
# facts about the same 120 million rows. Joining seven tables of that size needs seven hash
# tables of 120 million keys.
#
# So they are not joined. The staging table is an AggregatingMergeTree keyed on `cid` whose
# columns are `SimpleAggregateFunction(max, ...)`; each file is inserted filling only its own
# columns and leaving the rest at their defaults, and the merge that compacts the table before
# the swap is what combines them. `max` is the right combinator because the default is the
# smallest possible value in every case here - the empty string, zero, the epoch - so the one
# file that sets a column always wins. Memory is one merge's worth, not one join's.
#
# ## The bioactivity needs a script, and the reason is in the file names
#
# `Bioassay/Concise/CSV/Data/` is 2,015 zips of a thousand members each, and every member is
# itself gzipped. `unzip -p` across an archive yields a valid multi-member gzip stream that zcat
# reads in one pass - which looks like the answer and is not, because **the assay id is in the
# member's name and nowhere in its rows**. bioactivity.py opens them one at a time for that one
# reason. See the comment at the top of it.

PC_FTP="${PC_FTP:-https://ftp.ncbi.nlm.nih.gov/pubchem}"
# NCBI asks for a descriptive User-Agent with a contact address on automated access, and caps
# anonymous clients at three requests a second. One file at a time is well inside that.
PC_UA="${PC_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
PC_BATCH="${PC_BATCH:-100}"        # bioactivity zips per insert
PC_SKIP="${PC_SKIP:-}"             # space-separated table names to skip, for development
PC_CACHE=""

pc_init() { PC_CACHE="$STATE_DIR/files"; mkdir -p "$PC_CACHE"; }

pc_skip() { case " $PC_SKIP " in *" $1 "*) return 0 ;; *) return 1 ;; esac; }

# pc_get <path under /pubchem/> -> local path, downloaded if the size has changed
#
# `fetch` from common.sh asks with HEAD first and skips when the Content-Length matches what is
# already on disk, which is exactly the right test here: PubChem rebuilds these files nightly
# but only a changed file changes length.
pc_get() {
    # Two statements, not one `local rel=... dest=...`: bash expands every word of a command
    # before it assigns any of them, so `$(basename "$rel")` on the same line runs while `rel`
    # is still unset - which under `set -u` is "rel: unbound variable" and without it is an
    # empty path.
    local rel="$1"
    local dest="$PC_CACHE/$(basename "$rel")"
    FETCH_FORCE="${PC_FORCE:-0}" fetch "$PC_FTP/$rel" "$dest" >&2
    printf '%s\n' "$dest"
}

# pc_modified <path> -> the source's Last-Modified as a unix timestamp, 0 if it will not say
pc_modified() {
    local lm
    lm="$(curl -fsSIL --max-time 120 -A "$PC_UA" "$PC_FTP/$1" 2>/dev/null \
          | awk 'BEGIN{IGNORECASE=1} /^last-modified:/{sub(/^[^:]*: */, ""); print; exit}' | tr -d '\r')"
    [ -n "$lm" ] && date -u -d "$lm" +%s 2>/dev/null || echo 0
}

# pc_ledger <file> <target table> <local path> <rows>
pc_ledger() {
    ch_query "INSERT INTO \`$DB\`.pubchem_files (file, target, bytes, modified, rows)
              VALUES ('$1', '$2', $(stat -c %s "$3"), toDateTime($(pc_modified "$1"), 'UTC'), $4)"
}

# pc_load <extract> <table> <file> [<sed expr>...]
# Streams one cached file through clickhouse local into a staging table, and returns the rows.
pc_load() {
    local extract="$1" table="$2" path="$3"; shift 3
    local q qid
    q="$(sed -e "s|__FILE__|$path|g" "$@" "$DATASET_DIR/extract/$extract.sql")"
    qid="pubchem-$extract-$(basename "$path")-$$"
    local CH_INSERT_ARGS=(--min_insert_block_size_rows 20000000
                          --min_insert_block_size_bytes 2000000000)
    INSERT_QUERY_ID="$qid" ch_insert_local "$table" "$q" \
        --max_threads 16 --max_memory_usage 30000000000 \
        || die "$(basename "$path"): did not load"
    inserted_rows "$qid"
}

# pc_compounds - the seven-file merge described at the top.
pc_compounds() {
    # `_merge`, not `_staging`. `full_load` below calls `create_staging pubchem_compounds`,
    # which DROPs and recreates `pubchem_compounds_staging` - so naming this table that makes
    # full_load delete its own input and then replace the published table with nothing, with no
    # error until the DROP at the end of this function finds the table gone.
    local s=pubchem_compounds_merge path rows max_rows=0
    ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\` SYNC"
    ch_query "CREATE TABLE \`$DB\`.\`$s\` (
        cid UInt32,
        title SimpleAggregateFunction(max, String),
        smiles SimpleAggregateFunction(max, String),
        iupac_name SimpleAggregateFunction(max, String),
        inchi SimpleAggregateFunction(max, String),
        inchikey SimpleAggregateFunction(max, String),
        formula SimpleAggregateFunction(max, String),
        monoisotopic_mass SimpleAggregateFunction(max, Float64),
        exact_mass SimpleAggregateFunction(max, Float64),
        parent_cid SimpleAggregateFunction(max, UInt32),
        created SimpleAggregateFunction(max, Date))
        ENGINE = AggregatingMergeTree ORDER BY cid SETTINGS disk = '$(dataset_disk)'"

    local f col
    for f in SMILES:smiles Title:title IUPAC:iupac_name; do
        col="${f#*:}"; f="${f%%:*}"
        path="$(pc_get "Compound/Extras/CID-$f.gz")"
        rows="$(pc_load compound_text "$s" "$path" -e "s|__COLUMN__|$col|g")"
        log "CID-$f: $(printf "%'d" "$rows") rows -> $col"
        [ "$rows" -le "$max_rows" ] || max_rows="$rows"
        pc_ledger "Compound/Extras/CID-$f.gz" pubchem_compounds "$path" "$rows"
    done
    for f in InChI-Key:inchi Mass:mass Parent:parent Date:date; do
        local kind="${f#*:}"; f="${f%%:*}"
        path="$(pc_get "Compound/Extras/CID-$f.gz")"
        rows="$(pc_load "compound_$kind" "$s" "$path")"
        log "CID-$f: $(printf "%'d" "$rows") rows"
        [ "$rows" -le "$max_rows" ] || max_rows="$rows"
        pc_ledger "Compound/Extras/CID-$f.gz" pubchem_compounds "$path" "$rows"
    done

    # The merge is the join: one row per cid, every column filled by whichever file set it.
    #
    # The OPTIMIZE is only a speed-up. On 2026-12-09 it gave up waiting for five running merges
    # ("Cannot OPTIMIZE table: Timeout ... while waiting for already running merges"), and
    # without optimize_throw_if_noop that is reported as success. The plain SELECT then copied
    # 23 unmerged parts, and pubchem_compounds was published holding every cid seven times as
    # seven partial rows (869,753,000 rows for 125 million compounds). So the read is FINAL,
    # which combines whatever has not merged yet, and the swap is guarded by the row count.
    log "merging the compound facts ($(ch_query "SELECT count() FROM system.parts WHERE database = '$DB' AND table = '$s' AND active") parts)"
    ch_query "OPTIMIZE TABLE \`$DB\`.\`$s\` FINAL" --optimize_throw_if_noop 1 \
        || warn "OPTIMIZE FINAL on $s did not complete; the FINAL read below combines the parts instead"
    local st n
    st="$(create_staging pubchem_compounds)"
    ch_query "INSERT INTO \`$DB\`.\`$st\`
        SELECT cid, title, smiles, iupac_name, inchi, inchikey, formula,
               monoisotopic_mass, exact_mass, parent_cid, created
        FROM \`$DB\`.\`$s\` FINAL" --max_memory_usage 30000000000
    # One row per cid: no more rows than the largest of the seven files, and not far fewer.
    n="$(table_rows "$st")"
    if [ "$n" -gt "$max_rows" ] || [ "$n" -lt $((max_rows * 9 / 10)) ]; then
        die "pubchem_compounds: staging has $n rows but the largest compound file has $max_rows; not swapping (inspect $st and $s)"
    fi
    replace_from_staging pubchem_compounds "$st"
    log "pubchem_compounds: $(printf "%'d" "$n") compounds"
    ch_query "DROP TABLE \`$DB\`.\`$s\` SYNC"
}

# pc_simple <extract> <table> <source path>
pc_simple() {
    local extract="$1" table="$2" rel="$3" path rows s
    pc_skip "$table" && { log "$table: skipped"; return 0; }
    path="$(pc_get "$rel")"
    s="$(create_staging "$table")"
    rows="$(pc_load "$extract" "$s" "$path")"
    [ "${rows:-0}" -gt 0 ] || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "$rel: nothing loaded"; }
    REPLACE_MODE=move replace_from_staging "$table" "$s"
    pc_ledger "$rel" "$table" "$path" "$rows"
    log "$table: $(printf "%'d" "$rows") rows"
}

# pc_bioactivity - 2,015 zips, one insert per PC_BATCH of them.
#
# An insert against this disk costs about a second whatever it holds, and a part is a set of
# objects to create now and merge later, so one per zip would be more waiting than work.
#
# The zips are kept rather than deleted after loading. They are 7.2 GB together, and keeping
# them is what makes the weekly reload incremental: `fetch` skips a file whose Content-Length
# already matches, so a run after the first downloads only the archives PubChem rebuilt.
pc_bioactivity() {
    pc_skip pubchem_bioactivity && { log "pubchem_bioactivity: skipped"; return 0; }
    local s zips=() z path total=0 n=0
    s="$(create_staging pubchem_bioactivity)"
    mapfile -t zips < <(curl -fsSL --max-time 600 -A "$PC_UA" "$PC_FTP/Bioassay/Concise/CSV/Data/" \
                        | grep -oE '[0-9]{7}_[0-9]{7}\.zip' | sort -u)
    [ "${#zips[@]}" -gt 1000 ] || die "the bioactivity listing came back with ${#zips[@]} zips"
    log "${#zips[@]} bioactivity archives"
    local batch=()
    flush() {
        [ "${#batch[@]}" -gt 0 ] || return 0
        { for z in "${batch[@]}"; do python3 "$DATASET_DIR/bioactivity.py" "$PC_CACHE/$z"; done; } \
          | ch --min_insert_block_size_rows 20000000 --min_insert_block_size_bytes 2000000000 \
               --query "INSERT INTO \`$DB\`.\`$s\` (aid, sid, cid, outcome, score) FORMAT TSV"
        batch=()
    }
    for z in "${zips[@]}"; do
        path="$(pc_get "Bioassay/Concise/CSV/Data/$z")"
        batch+=("$z"); n=$((n + 1))
        if [ "${#batch[@]}" -ge "$PC_BATCH" ]; then
            flush
            total="$(ch_query "SELECT count() FROM \`$DB\`.\`$s\`")"
            log "$n of ${#zips[@]} archives, $(printf "%'d" "$total") measurements"
        fi
    done
    flush
    total="$(ch_query "SELECT count() FROM \`$DB\`.\`$s\`")"
    [ "${total:-0}" -gt 0 ] || die "no bioactivity loaded"
    REPLACE_MODE=move replace_from_staging pubchem_bioactivity "$s"
    log "pubchem_bioactivity: $(printf "%'d" "$total") measurements"
}

pubchem_run() {
    pc_init
    create_tables
    pc_skip pubchem_compounds || pc_compounds
    pc_simple assays     pubchem_assays     'Bioassay/Extras/bioassays.tsv.gz'
    pc_simple substances pubchem_substances 'Substance/Extras/SID-Map.gz'
    pc_simple synonyms   pubchem_synonyms   'Compound/Extras/CID-Synonym-filtered.gz'
    pc_simple references pubchem_references 'Compound/Extras/CID-PMID.gz'
    pc_simple patents    pubchem_patents    'Compound/Extras/CID-Patent.gz'
    pc_bioactivity
    log "done: $(table_rows pubchem_compounds) compounds, $(table_rows pubchem_bioactivity) measurements"
}
