# GEOROC precompiled files from GRO.data, rebuilt whole and swapped in when a compilation changes.
#
# The unit of work is one CSV file (about 450 of them in the ten tectonic-setting compilations,
# more in Minerals and Melt Inclusions). Each is downloaded into a cache keyed by its MD5 - so a
# file that has not changed between releases, or a run that died halfway, is never fetched twice -
# then parsed by parse.py and inserted into staging tables under a query id fixed per run and file.
# drop_parts_of undoes a half-done insert before a retry; a file's ledger line is written only
# after its inserts are counted. An interrupted run keeps its staging and resumes. Only when every
# file of the manifest is in, and the totals check out, do the staging tables replace the
# published ones.
#
# GRO.data is slow and drops connections (see grodata.py), so downloads retry patiently and run
# two at a time. A 403 or 429 stops the run at once.
#
#   GEOROC_JOBS=2                     files in flight
#   GEOROC_DOIS="doi:10.25625/..."    only these compilations - smoke tests; never swaps
#   GEOROC_FILES="a.csv b.csv"        only these files of the manifest - smoke tests; never swaps
#   GEOROC_MANIFEST_FILE=<tsv>        use this manifest instead of asking GRO.data - smoke tests

GEOROC_JOBS="${GEOROC_JOBS:-2}"
# Files larger than this (bytes) are staged on their own; see georoc_stage_big.
GEOROC_BIG_FILE="${GEOROC_BIG_FILE:-50000000}"
# Every compilation DIGIS publishes on GRO.data (https://georoc.eu lists the same fourteen). See
# the README for what each holds and how they overlap; 4EZ7ID, the sample metadata, is the
# descriptive half of the same rows and is not loaded.
GEOROC_ALL_DOIS=(
    doi:10.25625/1KRR1P   # Archaean Cratons
    doi:10.25625/1VOFM5   # Complex Volcanic Settings
    doi:10.25625/WSTPOX   # Continental Flood Basalts
    doi:10.25625/PVFZCE   # Convergent Margins
    doi:10.25625/RZZ9VM   # Intraplate Volcanic Rocks
    doi:10.25625/AVLFC2   # Ocean Basin Flood Basalts
    doi:10.25625/WFJZKY   # Ocean Island Groups
    doi:10.25625/JRZIJF   # Oceanic Plateaus
    doi:10.25625/KAIVCT   # Rift Volcanics
    doi:10.25625/JUQK7N   # Seamounts
    doi:10.25625/SGFTFN   # Minerals
    doi:10.25625/7JW6XU   # Melt Inclusions
)
GEOROC_RUN_DIR="$STATE_DIR/reload"
GEOROC_CACHE="$STATE_DIR/files"
GEOROC_BLOCK_MARKER="$GEOROC_RUN_DIR/blocked"
GEOROC_S_STAGE=georoc_samples_staging
GEOROC_V_STAGE=georoc_values_staging
GEOROC_R_STAGE=georoc_references_staging

georoc_py() { python3 -I "$DATASET_DIR/$1" "${@:2}"; }

georoc_dois() {
    if [ -n "${GEOROC_DOIS:-}" ]; then tr ' ,' '\n\n' <<<"$GEOROC_DOIS" | sed '/^$/d'
    else printf '%s\n' "${GEOROC_ALL_DOIS[@]}"; fi
}

# georoc_manifest <out>: the current file list of every compilation, from GRO.data.
georoc_manifest() {
    local out="$1" rc=0
    # A saved manifest instead of asking GRO.data - for smoke tests while it is unreachable.
    if [ -n "${GEOROC_MANIFEST_FILE:-}" ]; then cp "$GEOROC_MANIFEST_FILE" "$out"; return 0; fi
    mapfile -t dois < <(georoc_dois)
    georoc_py grodata.py manifest "${dois[@]}" > "$out.tmp" || rc=$?
    [ "$rc" != 2 ] || die "GRO.data refused the metadata requests"
    [ "$rc" = 0 ] || die "could not read the file lists from GRO.data"
    local n; n="$(wc -l < "$out.tmp")"
    # A compilation with no files would mean a listing gone wrong, not an empty compilation.
    [ "$(cut -f1 "$out.tmp" | sort -u | wc -l)" = "${#dois[@]}" ] || die "the manifest is missing compilations"
    [ -z "${GEOROC_DOIS:-}" ] && [ "$n" -lt 400 ] && die "only $n files listed on GRO.data; refusing"
    mv "$out.tmp" "$out"
}

# georoc_load_file <file_id>  (a worker; runs under xargs)
georoc_load_file() {
    local id="$1" line doi title version fname md5 size csv out rc=0 counts nr nv nref unk run qs qv
    [ ! -e "$GEOROC_BLOCK_MARKER" ] || return 1
    run="$(cat "$GEOROC_RUN_DIR/run_id")"
    line="$(awk -F'\t' -v id="$id" '$4 == id' "$GEOROC_RUN_DIR/manifest.tsv")"
    [ -n "$line" ] || die "file $id is not in the manifest"
    IFS=$'\t' read -r doi title version _ fname md5 size _ <<<"$line"
    mkdir -p "$GEOROC_CACHE"
    csv="$GEOROC_CACHE/$md5.csv"
    georoc_py grodata.py download "$id" "$md5" "$csv" || rc=$?
    if [ "$rc" = 2 ]; then
        touch "$GEOROC_BLOCK_MARKER"; warn "$fname: GRO.data refused the download; stopping"; return 1
    elif [ "$rc" != 0 ]; then
        warn "$fname: could not be downloaded"; return 1
    fi
    out="$GEOROC_RUN_DIR/parsed/$id"
    rm -rf "$out"
    # A file that does not parse is a format change, not a bad download (the MD5 matched): stop
    # the run rather than load the rest around a hole.
    counts="$(georoc_py parse.py "$csv" "$out" "$title" "$fname")" \
        || { touch "$GEOROC_BLOCK_MARKER"; warn "$fname: could not be parsed; stopping"; return 1; }
    read -r nr nv nref unk <<<"$counts"
    [ "$unk" = "-" ] || log "$fname: descriptive columns kept in attributes: $unk"
    if [ "$size" -gt "$GEOROC_BIG_FILE" ]; then
        georoc_stage_big "$id" "$fname" "$out" "$nr" "$nv" || return 1
    else
        qs="georoc-$run-$id-s"; qv="georoc-$run-$id-v"
        drop_parts_of "$GEOROC_S_STAGE" "$qs"
        drop_parts_of "$GEOROC_V_STAGE" "$qv"
        if ! { georoc_insert "$GEOROC_S_STAGE" "$out/samples.jsonl" "$qs" \
               && georoc_insert "$GEOROC_V_STAGE" "$out/values.jsonl" "$qv"; }; then
            drop_parts_of "$GEOROC_S_STAGE" "$qs"; drop_parts_of "$GEOROC_V_STAGE" "$qv"
            warn "$fname: the insert failed"; return 1
        fi
        local ws=0 wv=0
        [ "$nr" = 0 ] || ws="$(inserted_rows "$qs")"
        [ "$nv" = 0 ] || wv="$(inserted_rows "$qv")"
        if [ "$ws" != "$nr" ] || [ "$wv" != "$nv" ]; then
            drop_parts_of "$GEOROC_S_STAGE" "$qs"; drop_parts_of "$GEOROC_V_STAGE" "$qv"
            warn "$fname: read $nr rows and $nv values but the inserts wrote $ws and $wv"; return 1
        fi
    fi
    rm -f "$out/samples.jsonl" "$out/values.jsonl"   # keep references.jsonl for the merge
    printf '%s\t%s\t%s\t%s\n' "$id" "$nr" "$nv" "$nref" > "$GEOROC_RUN_DIR/done/$id"
    log "$fname: $nr rows, $nv values, $nref references"
}

# georoc_stage_big <file id> <name> <parsed dir> <rows> <values>
# A file of hundreds of megabytes (the big mineral groups: zircons, feldspars, olivines,
# clinopyroxenes) inserts for minutes, long enough for merges to fold its first parts into parts no
# query id owns, after which drop_parts_of cannot undo it (the crux lesson). So such a file goes
# into staging tables of its own, is counted there, and only then is moved into the run's staging.
# A failure is undone by dropping its own tables. The two moves are the one window left: a run
# killed between them leaves the samples moved and the values not, and the swap's count check
# then refuses - delete .state/georoc/reload and start again if that ever happens.
georoc_stage_big() {
    local id="$1" fname="$2" out="$3" nr="$4" nv="$5" ss sv
    ss="$(create_staging georoc_samples "georoc_samples_stage_$id")"
    sv="$(create_staging georoc_values "georoc_values_stage_$id")"
    if ! { georoc_insert "$ss" "$out/samples.jsonl" "georoc-big-$id-s-$RANDOM" \
           && georoc_insert "$sv" "$out/values.jsonl" "georoc-big-$id-v-$RANDOM"; } \
       || [ "$(table_rows "$ss")" != "$nr" ] || [ "$(table_rows "$sv")" != "$nv" ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$ss\` $DROP_LIMITS"
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$sv\` $DROP_LIMITS"
        warn "$fname: the insert failed or wrote a different number of rows than were read"
        return 1
    fi
    append_from_staging "$GEOROC_S_STAGE" "$ss"
    append_from_staging "$GEOROC_V_STAGE" "$sv"
}

# Unknown fields are an error: a key parse.py writes that the table lacks must not vanish.
georoc_insert() {
    local t="$1" f="$2" q="$3"
    [ -s "$f" ] || return 0
    ch --query_id "$q" --input_format_skip_unknown_fields 0 \
       --query "INSERT INTO \`$DB\`.\`$t\` FORMAT JSONEachRow" < "$f"
}

# georoc_current: the manifest of the published tables, in the same TSV shape, for comparison.
georoc_current() {
    ch_query "SELECT doi, compilation, version, file_id, file, md5, size, file_doi
              FROM \`$DB\`.georoc_files ORDER BY doi, file_id FORMAT TSV" 2>/dev/null || true
}

# georoc_reload [--if-changed]
georoc_reload() {
    local if_changed="${1:-}" todo=() id
    mkdir -p "$GEOROC_RUN_DIR"
    georoc_manifest "$GEOROC_RUN_DIR/manifest.new"
    if [ "$if_changed" = --if-changed ] && [ ! -s "$GEOROC_RUN_DIR/run_id" ] \
       && diff -q <(sort "$GEOROC_RUN_DIR/manifest.new") <(georoc_current | sort) >/dev/null; then
        log "no compilation has changed on GRO.data since the last load; nothing to do"
        rm -f "$GEOROC_RUN_DIR/manifest.new"
        return 0
    fi

    # Resume only a run built from the same manifest: a release in between means starting over.
    if [ -s "$GEOROC_RUN_DIR/run_id" ] && cmp -s "$GEOROC_RUN_DIR/manifest.new" "$GEOROC_RUN_DIR/manifest.tsv" \
       && table_exists "$GEOROC_S_STAGE" && table_exists "$GEOROC_V_STAGE"; then
        log "resuming run $(cat "$GEOROC_RUN_DIR/run_id"): $(find "$GEOROC_RUN_DIR/done" -type f | wc -l) file(s) already staged"
        rm -f "$GEOROC_RUN_DIR/manifest.new"
    else
        find "$GEOROC_RUN_DIR" -mindepth 1 -not -name manifest.new -delete
        mv "$GEOROC_RUN_DIR/manifest.new" "$GEOROC_RUN_DIR/manifest.tsv"
        mkdir -p "$GEOROC_RUN_DIR/done" "$GEOROC_RUN_DIR/parsed"
        create_staging georoc_samples "$GEOROC_S_STAGE" >/dev/null
        create_staging georoc_values "$GEOROC_V_STAGE" >/dev/null
        date -u +%Y%m%d%H%M%S > "$GEOROC_RUN_DIR/run_id"
        log "new run $(cat "$GEOROC_RUN_DIR/run_id"): $(wc -l < "$GEOROC_RUN_DIR/manifest.tsv") files in $(cut -f1 "$GEOROC_RUN_DIR/manifest.tsv" | sort -u | wc -l) compilations"
    fi
    rm -f "$GEOROC_BLOCK_MARKER"

    while IFS=$'\t' read -r _ _ _ id fname _; do
        [ -e "$GEOROC_RUN_DIR/done/$id" ] && continue
        if [ -n "${GEOROC_FILES:-}" ] && ! grep -qw -- "$fname" <<<"$GEOROC_FILES"; then continue; fi
        todo+=("$id")
    done < "$GEOROC_RUN_DIR/manifest.tsv"
    log "${#todo[@]} file(s) to load, $GEOROC_JOBS at a time"
    local ok=1
    if [ "${#todo[@]}" -gt 0 ]; then
        printf '%s\n' "${todo[@]}" \
            | DATASETS_NO_LOCK=1 xargs -P "$GEOROC_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --unit || ok=0
    fi
    [ ! -e "$GEOROC_BLOCK_MARKER" ] || die "stopped: GRO.data refused us or a file did not parse; the next run resumes"
    [ "$ok" = 1 ] || die "at least one file failed; the next run resumes from the staged files"
    georoc_swap
}

georoc_swap() {
    local n m nr nv ss sv prev refs
    n="$(find "$GEOROC_RUN_DIR/done" -type f | wc -l)"; m="$(wc -l < "$GEOROC_RUN_DIR/manifest.tsv")"
    if [ "$n" -ne "$m" ] || [ -n "${GEOROC_DOIS:-}${GEOROC_FILES:-}${GEOROC_MANIFEST_FILE:-}" ]; then
        log "$n of $m files staged; not swapping (a narrowed run stops here)"
        return 0
    fi
    read -r nr nv < <(cat "$GEOROC_RUN_DIR"/done/* | awk -F'\t' '{r+=$2; v+=$3} END {print r+0, v+0}')
    ss="$(table_rows "$GEOROC_S_STAGE")"; sv="$(table_rows "$GEOROC_V_STAGE")"
    [ "$ss" = "$nr" ] && [ "$sv" = "$nv" ] \
        || die "staging holds $ss rows and $sv values, the ledger says $nr and $nv; not swapping"
    prev="$(ch_query "SELECT count() FROM \`$DB\`.georoc_samples")"
    if [ "${prev:-0}" -gt 0 ] && [ "$nr" -lt $((prev * 90 / 100)) ] && [ "${GEOROC_ALLOW_SHRINK:-0}" != 1 ]; then
        die "staged $nr rows, the published table has $prev; set GEOROC_ALLOW_SHRINK=1 if that is real"
    fi

    # References: GEOROC's full list, plus anything only a file's own section has.
    local list="$GEOROC_RUN_DIR/reference_list.csv"
    fetch https://georoc.eu/georoc/reference_list.csv "$list" || die "could not download GEOROC's reference list"
    refs="$GEOROC_RUN_DIR/references.jsonl"
    georoc_py grodata.py references "$list" $(find "$GEOROC_RUN_DIR/parsed" -name references.jsonl) > "$refs" \
        || die "could not merge the references"
    create_staging georoc_references "$GEOROC_R_STAGE" >/dev/null
    georoc_insert "$GEOROC_R_STAGE" "$refs" "georoc-$(cat "$GEOROC_RUN_DIR/run_id")-refs"
    [ "$(table_rows "$GEOROC_R_STAGE")" = "$(wc -l < "$refs")" ] || die "the references did not all insert"

    replace_from_staging georoc_samples "$GEOROC_S_STAGE"
    replace_from_staging georoc_values "$GEOROC_V_STAGE"
    replace_from_staging georoc_references "$GEOROC_R_STAGE"

    # The ledger, rebuilt to match: one row per file, with the counts the loader measured.
    local now; now="$(date -u '+%F %T')"
    # join's output: file_id, then the manifest's other fields (doi, title, version, filename, md5,
    # size, file_doi), then the ledger's (rows, values, references).
    LC_ALL=C join -t $'\t' -1 4 -2 1 \
        <(LC_ALL=C sort -t $'\t' -k4,4 "$GEOROC_RUN_DIR/manifest.tsv") \
        <(cat "$GEOROC_RUN_DIR"/done/* | LC_ALL=C sort -t $'\t' -k1,1) \
        | awk -F'\t' -v now="$now" 'BEGIN {OFS="\t"} {print $3, $2, $4, $5, $1, $8, $6, $7, $9, $10, $11, now}' \
        > "$GEOROC_RUN_DIR/ledger.tsv"
    [ "$(wc -l < "$GEOROC_RUN_DIR/ledger.tsv")" = "$m" ] || die "the ledger does not cover every file"
    create_staging georoc_files georoc_files_staging >/dev/null
    ch --query "INSERT INTO \`$DB\`.georoc_files_staging
                (compilation, doi, version, file, file_id, file_doi, md5, size, data_rows, value_rows, reference_entries, loaded_at)
                FORMAT TSV" < "$GEOROC_RUN_DIR/ledger.tsv"
    replace_from_staging georoc_files georoc_files_staging
    rm -rf "$GEOROC_RUN_DIR"
    log "done: $nr rows and $nv values from $m files swapped in"
}
