# OMat24 - Meta FAIR's Open Materials 2024 DFT dataset, and the sAlex subsample published with it.
#
# The data is not on the Hugging Face hub itself: https://huggingface.co/datasets/facebook/OMAT24
# (public, not gated, CC BY 4.0) holds only a README whose tables link to tarballs on
# dl.fbaipublicfiles.com. Measured 2026-11-29 with HEAD requests: 24 tarballs, 206.1 GB, all
# static since 2024-10-18 (train, sAlex) and 2024-12-20 (the corrected validation files).
#
# Each tarball is gzip of a tar of ASE LMDB files ("*.aselmdb", 30-120 MB each, plus a lock file
# and sometimes a metadata .npz that we do not need). stream.py reads them straight off the
# download: no tarball is ever stored, only the one LMDB file being read. Rows are zlib-compressed
# JSON, which ClickHouse parses; Python only unpacks LMDB and zlib.
#
# Resumable at the LMDB file: the files already in omat24 for a tarball's split and subset are
# skipped (the table is the ledger), and each batch of files goes through its own staging table, so
# a batch is either entirely in omat24 or not at all. A gzip stream cannot be entered in the middle,
# so a resumed tarball is downloaded again from the start and the loaded files skipped as they
# pass; the largest is 34 GB, about twelve minutes at the ~50 MB/s one connection gets.
#
# The row counts below are the README's own; the monitor checks every subset against them.

OMAT24_BASE="https://dl.fbaipublicfiles.com/opencatalystproject/data/omat"
OMAT24_UA="ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)"

# split subset url-path rows
omat24_archives() {
    cat <<'EOF'
train rattled-1000 241018/omat/train/rattled-1000.tar.gz 11388510
train rattled-1000-subsampled 241018/omat/train/rattled-1000-subsampled.tar.gz 3879741
train rattled-500 241018/omat/train/rattled-500.tar.gz 6922197
train rattled-500-subsampled 241018/omat/train/rattled-500-subsampled.tar.gz 3975416
train rattled-300 241018/omat/train/rattled-300.tar.gz 6319139
train rattled-300-subsampled 241018/omat/train/rattled-300-subsampled.tar.gz 3464007
train aimd-from-PBE-1000-npt 241018/omat/train/aimd-from-PBE-1000-npt.tar.gz 21269486
train aimd-from-PBE-1000-nvt 241018/omat/train/aimd-from-PBE-1000-nvt.tar.gz 20256650
train aimd-from-PBE-3000-npt 241018/omat/train/aimd-from-PBE-3000-npt.tar.gz 6076290
train aimd-from-PBE-3000-nvt 241018/omat/train/aimd-from-PBE-3000-nvt.tar.gz 7839846
train rattled-relax 241018/omat/train/rattled-relax.tar.gz 9433303
val rattled-1000 241220/omat/val/rattled-1000.tar.gz 117004
val rattled-1000-subsampled 241220/omat/val/rattled-1000-subsampled.tar.gz 39785
val rattled-500 241220/omat/val/rattled-500.tar.gz 71522
val rattled-500-subsampled 241220/omat/val/rattled-500-subsampled.tar.gz 41021
val rattled-300 241220/omat/val/rattled-300.tar.gz 65235
val rattled-300-subsampled 241220/omat/val/rattled-300-subsampled.tar.gz 35579
val aimd-from-PBE-1000-npt 241220/omat/val/aimd-from-PBE-1000-npt.tar.gz 212737
val aimd-from-PBE-1000-nvt 241220/omat/val/aimd-from-PBE-1000-nvt.tar.gz 205165
val aimd-from-PBE-3000-npt 241220/omat/val/aimd-from-PBE-3000-npt.tar.gz 62130
val aimd-from-PBE-3000-nvt 241220/omat/val/aimd-from-PBE-3000-nvt.tar.gz 79977
val rattled-relax 241220/omat/val/rattled-relax.tar.gz 95206
train sAlex 241018/sAlex/train.tar.gz 10447765
val sAlex 241018/sAlex/val.tar.gz 553218
EOF
}

omat24_prereqs() {
    ensure_prereqs clickhouse curl pigz python3
    python3 -E -P -c 'import lmdb' 2>/dev/null || pip_install lmdb
    python3 -E -P -c 'import lmdb' || die "the Python lmdb module could not be installed"
}

# The SELECT that turns stream.py's lines into omat24 rows. Every key of the ASE row and of its
# data dict is named here; a row with any other key fails the insert rather than losing it.
OMAT24_ELEMENTS="['H','He','Li','Be','B','C','N','O','F','Ne','Na','Mg','Al','Si','P','S','Cl','Ar','K','Ca','Sc','Ti','V','Cr','Mn','Fe','Co','Ni','Cu','Zn','Ga','Ge','As','Se','Br','Kr','Rb','Sr','Y','Zr','Nb','Mo','Tc','Ru','Rh','Pd','Ag','Cd','In','Sn','Sb','Te','I','Xe','Cs','Ba','La','Ce','Pr','Nd','Pm','Sm','Eu','Gd','Tb','Dy','Ho','Er','Tm','Yb','Lu','Hf','Ta','W','Re','Os','Ir','Pt','Au','Hg','Tl','Pb','Bi','Po','At','Rn','Fr','Ra','Ac','Th','Pa','U','Np','Pu','Am','Cm','Bk','Cf','Es','Fm','Md','No','Lr','Rf','Db','Sg','Bh','Hs','Mt','Ds','Rg','Cn','Nh','Fl','Mc','Lv','Ts','Og']"
OMAT24_KEYS="['numbers','positions','unique_id','pbc','cell','initial_magmoms','calculator','calculator_parameters','energy','forces','stress','ctime','user','mtime','data']"
OMAT24_DATA_KEYS="['sid','calc_id','task_type','composition_reduced','prototype_label','prototype_error','energy_corrected_mp2020','energy_correction_uncertainty_mp2020','energy_adjustments_mp2020','correction_warnings','elements','parent_id','parent_prototype_label']"

omat24_select() {
    local file="$1" split="$2" subset="$3"
    cat <<EOF
SELECT
    '$split' AS split, '$subset' AS subset, source_file, source_row,
    JSONExtractString(data, 'sid') AS sid,
    JSONExtractString(data, 'parent_id') AS parent_id,
    if(subset LIKE 'aimd-%' OR subset = 'rattled-relax', toUInt32OrNull(extract(sid, '_(\\\\d+)\$')), NULL) AS frame,
    JSONExtractString(d, 'unique_id') AS unique_id,
    JSONExtractString(data, 'task_type') AS task_type,
    JSONExtractString(data, 'calc_id') AS calc_id,
    length(numbers) AS natoms,
    numbers,
    arraySort(arrayDistinct(arrayMap(z -> $OMAT24_ELEMENTS[z], numbers))) AS elements,
    arrayStringConcat(arrayMap(e -> e || if(countEqual(arrayMap(z -> $OMAT24_ELEMENTS[z], numbers), e) = 1, '',
                                            toString(countEqual(arrayMap(z -> $OMAT24_ELEMENTS[z], numbers), e))),
                               elements)) AS formula,
    JSONExtractString(data, 'composition_reduced') AS composition_reduced,
    JSONExtractString(data, 'prototype_label') AS prototype_label,
    JSONExtractString(data, 'parent_prototype_label') AS parent_prototype_label,
    JSONExtractString(data, 'prototype_error') AS prototype_error,
    JSONExtract(d, 'cell', 'Array(Array(Float64))') AS cell,
    JSONExtract(d, 'pbc', 'Array(Bool)') AS pbc,
    JSONExtract(d, 'positions', 'Array(Array(Float64))') AS positions,
    JSONExtract(d, 'energy', 'Float64') AS energy,
    JSONExtract(d, 'forces', 'Array(Array(Float64))') AS forces,
    JSONExtract(d, 'stress', 'Array(Float64)') AS stress,
    JSONExtract(d, 'initial_magmoms', 'Array(Float64)') AS initial_magmoms,
    JSONExtract(data, 'energy_corrected_mp2020', 'Nullable(Float64)') AS energy_corrected_mp2020,
    JSONExtract(data, 'energy_correction_uncertainty_mp2020', 'Nullable(Float64)') AS energy_correction_uncertainty_mp2020,
    JSONExtract(data, 'energy_adjustments_mp2020', 'Array(String)') AS energy_adjustments_mp2020,
    JSONExtract(data, 'correction_warnings', 'Array(String)') AS correction_warnings
FROM
(
    SELECT source_file, source_row, d, JSONExtractRaw(d, 'data') AS data,
           JSONExtract(d, 'numbers', 'Array(UInt8)') AS numbers
    FROM file('$file', TSVRaw, 'source_file String, source_row UInt32, d String')
    WHERE throwIf(NOT hasAll($OMAT24_KEYS, JSONExtractKeys(d)), 'an OMat24 row has a key the loader does not know') = 0
      AND throwIf(NOT hasAll($OMAT24_DATA_KEYS, JSONExtractKeys(data)), 'an OMat24 data dict has a key the loader does not know') = 0
      AND throwIf(length(numbers) = 0 OR length(numbers) != length(JSONExtract(d, 'positions', 'Array(Array(Float64))'))
                  OR length(numbers) != length(JSONExtract(d, 'forces', 'Array(Array(Float64))')), 'an OMat24 row has mismatched atom arrays') = 0
)
EOF
}

# Called by stream.py, through insert-batch.sh, once per batch: stage, check, move.
omat24_insert_batch() {
    local file="$1" rows="$2" files="$3" seq="$4" s n f
    s="$(create_staging omat24 "omat24_stage_$(omat24_tag "$OMAT24_SPLIT" "$OMAT24_SUBSET")_$seq")"
    ch_insert_local "$s" "$(omat24_select "$file" "$OMAT24_SPLIT" "$OMAT24_SUBSET")" \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "$OMAT24_SPLIT/$OMAT24_SUBSET batch $seq: the insert failed"; }
    read -r n f < <(ch_query "SELECT count(), uniqExact(source_file) FROM \`$DB\`.\`$s\`")
    if [ "$n" != "$rows" ] || [ "$f" != "$files" ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"
        die "$OMAT24_SPLIT/$OMAT24_SUBSET batch $seq: staged $n rows from $f files, the stream sent $rows from $files"
    fi
    append_from_staging omat24 "$s"
    log "$OMAT24_SPLIT/$OMAT24_SUBSET batch $seq: $n rows from $f files"
}

omat24_tag() { printf '%s_%s' "$1" "$2" | tr -c 'A-Za-z0-9_\n' '_'; }

# omat24_load_archive <split> <subset> <path> <expected rows>
omat24_load_archive() {
    local split="$1" subset="$2" path="$3" expect="$4" url hdr len mod tag work have rc stats files rows
    url="$OMAT24_BASE/$path"
    hdr="$(curl -fsSI -A "$OMAT24_UA" --retry 5 "$url")" || die "$split/$subset: HEAD $url failed"
    len="$(awk 'tolower($1) == "content-length:" {gsub("\r", ""); print $2}' <<<"$hdr")"
    mod="$(awk 'tolower($1) == "last-modified:" {$1 = ""; gsub("\r", ""); sub(/^ /, ""); print}' <<<"$hdr")"
    [ -n "$len" ] || die "$split/$subset: no Content-Length for $url"

    if [ "$(ch_query "SELECT count() FROM \`$DB\`.omat24_archives FINAL
                      WHERE split = '$split' AND subset = '$subset' AND content_length = $len")" != 0 ] \
       && [ -z "${OMAT24_MAX_FILES:-}" ]; then
        log "$split/$subset: already loaded"
        return 0
    fi
    tag="$(omat24_tag "$split" "$subset")"
    work="$WORK_DIR/$tag"
    rm -rf "$work"; mkdir -p "$work"
    # A staging table left by an interrupted run never reached omat24; drop it before starting.
    for s in $(ch_query "SELECT name FROM system.tables WHERE database = '$DB' AND name LIKE 'omat24\\_stage\\_${tag}\\_%'"); do
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\` $DROP_LIMITS"
    done
    ch_query "SELECT DISTINCT source_file FROM \`$DB\`.omat24 WHERE split = '$split' AND subset = '$subset'" > "$work/done"
    have="$(grep -c . "$work/done" || true)"
    log "$split/$subset: $have files already loaded; fetching $url ($((len / 1000000)) MB)"

    # DOWNLOAD FIRST, THEN READ. This used to stream curl straight into the parser, and on the first
    # production run (2026-11-29) the CDN broke off one long stream every ten minutes or so - an
    # HTTP/2 PROTOCOL_ERROR, or a body that simply ended early - which cost five train tarballs in
    # under half an hour. A gzip stream cannot be resumed in the middle, so every break meant
    # downloading the tarball again from byte zero, and a tarball bigger than about ten minutes of
    # transfer could never finish. Here the file is fetched with byte-range resume beside the work
    # directory (which is wiped on each attempt, the download is not), and deleted once the
    # tarball is recorded complete. The sidecar holds the size and date the partial file belongs
    # to, so a re-released tarball does not get its new bytes appended to the old ones.
    local tgz="$WORK_DIR/$tag.tar.gz" size tries=0
    if [ "$(cat "$tgz.src" 2>/dev/null)" != "$len $mod" ]; then
        rm -f "$tgz"
        printf '%s\n' "$len $mod" > "$tgz.src"
    fi
    while :; do
        size="$(stat -c %s "$tgz" 2>/dev/null || echo 0)"
        [ "$size" -lt "$len" ] || break
        tries=$((tries + 1))
        [ "$tries" -le "${OMAT24_DOWNLOAD_TRIES:-50}" ] \
            || die "$split/$subset: the download is stuck at $size of $len bytes after $((tries - 1)) attempts"
        [ "$tries" = 1 ] || { log "$split/$subset: the download broke off at $size of $len bytes; resuming"; sleep 15; }
        curl -fsS --http1.1 -A "$OMAT24_UA" -C - --speed-limit 1000000 --speed-time 300 -o "$tgz" "$url" || true
    done
    [ "$size" = "$len" ] || die "$split/$subset: downloaded $size bytes, the server said $len"

    export OMAT24_SPLIT="$split" OMAT24_SUBSET="$subset"
    set +e
    pigz -dc "$tgz" \
        | python3 -E -P "$DATASET_DIR/stream.py" --workdir "$work" --done "$work/done" --batch-bytes "${OMAT24_BATCH_BYTES:-2147483648}" \
            ${OMAT24_MAX_FILES:+--max-files "$OMAT24_MAX_FILES"} \
            --insert bash "$DATASET_DIR/insert-batch.sh" > "$work/stats"
    local st=("${PIPESTATUS[@]}")
    set -e
    # With --max-files python stops early and pigz dies of SIGPIPE; that is the smoke test.
    if [ "${st[1]}" != 0 ]; then die "$split/$subset: stream.py failed (exit ${st[1]})"; fi
    if [ -z "${OMAT24_MAX_FILES:-}" ] && [ "${st[0]}" != 0 ]; then
        rm -f "$tgz" "$tgz.src"
        die "$split/$subset: the downloaded tarball does not decompress (pigz ${st[0]}); deleted it, rerun to fetch it again"
    fi
    stats="$(cat "$work/stats")"
    log "$split/$subset: $stats"
    [ -z "${OMAT24_MAX_FILES:-}" ] || return 0
    case "$stats" in *'"other_members": []'*) ;; *) die "$split/$subset: the tarball holds files the loader does not know: $stats" ;; esac

    read -r files rows < <(ch_query "SELECT uniqExact(source_file), count() FROM \`$DB\`.omat24 WHERE split = '$split' AND subset = '$subset'")
    [ "$rows" = "$expect" ] || die "$split/$subset: $rows rows in the table, the README says $expect"
    ch_query "INSERT INTO \`$DB\`.omat24_archives VALUES ('$split', '$subset', '$url', $len, '$mod', $files, $rows, now())"
    log "$split/$subset: complete, $rows rows from $files files"
    rm -rf "$work" "$tgz" "$tgz.src"
}

# Every tarball, OMAT24_JOBS at a time (default 2: the rows are wide and the writer's memory is
# shared). OMAT24_ONLY=<subset>[,<subset>] and OMAT24_SPLIT_ONLY=train|val narrow it for tests.
omat24_run() {
    local jobs="${OMAT24_JOBS:-2}" list
    list="$(omat24_archives | awk -v only="${OMAT24_ONLY:-}" -v sp="${OMAT24_SPLIT_ONLY:-}" '
        BEGIN { n = split(only, o, ","); for (i = 1; i <= n; i++) want[o[i]] = 1 }
        (only == "" || ($2 in want)) && (sp == "" || $1 == sp)')"
    [ -n "$list" ] || die "no tarballs selected"
    # Up to OMAT24_PASSES passes, each over the tarballs not yet recorded in omat24_archives. The
    # CDN breaks off a long download now and then (an HTTP/2 PROTOCOL_ERROR, a short gzip stream:
    # four of eleven train tarballs on the first production run, 2026-11-29), and a tarball resumes
    # by skipping the files already loaded, so another pass is the cure. A pass over only the
    # pending ones, because a complete tarball would otherwise be streamed through again.
    local pending="$list" missing pass passes="${OMAT24_PASSES:-3}"
    for ((pass = 1; pass <= passes; pass++)); do
        # Smallest first, so that the validation files are in and checkable early.
        printf '%s\n' "$pending" | sort -k4,4n | DATASETS_NO_LOCK=1 xargs -P "$jobs" -L 1 "$SCRIPT_PATH" --unit \
            || warn "at least one tarball failed in pass $pass of $passes; see above"
        pending="$(printf '%s\n' "$list" | while read -r split subset path size; do
            [ "$(ch_query "SELECT count() FROM \`$DB\`.omat24_archives FINAL WHERE split = '$split' AND subset = '$subset'")" != 0 ] \
                || echo "$split $subset $path $size"
        done)"
        [ -n "$pending" ] && [ -z "${OMAT24_MAX_FILES:-}" ] || break
        [ "$pass" = "$passes" ] || log "pass $pass left $(grep -c . <<<"$pending") tarball(s) incomplete; resuming them"
    done
    missing="$(awk 'NF {print $1 "/" $2}' <<<"$pending")"
    [ -z "$missing" ] || [ -n "${OMAT24_MAX_FILES:-}" ] || die "not complete: $(echo $missing)"
    log "done"
}

# Release check for the update: the README on the hub lists every tarball. A link that is not in
# omat24_archives means a new release, which needs a person to look at it.
omat24_check_release() {
    local readme known new
    readme="$(curl -fsSL -A "$OMAT24_UA" --retry 3 https://huggingface.co/datasets/facebook/OMAT24/resolve/main/README.md)" \
        || die "could not fetch the OMat24 README from the hub"
    known="$(omat24_archives | awk -v b="$OMAT24_BASE/" '{print b $3}' | sort)"
    new="$(grep -oE 'https://dl\.fbaipublicfiles\.com/[^) ]+\.tar\.gz' <<<"$readme" | sort -u \
           | grep -v 'omat24_1M_' | comm -23 - <(printf '%s\n' "$known"))" || true
    [ -z "$new" ] || die "the OMat24 README links tarballs this loader does not know (a new release?): $(echo $new)"
}
