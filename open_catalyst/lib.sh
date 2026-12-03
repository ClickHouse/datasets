# Open Catalyst Project - OC20, OC22 and ODAC23, Meta FAIR's DFT datasets of catalyst surfaces
# and metal-organic frameworks. Everything is on dl.fbaipublicfiles.com, CC BY 4.0, no account.
# Documented at https://fair-chem.github.io (catalysts/datasets/oc20, oc22; dac/datasets/odac23).
#
# What is loaded, and why from these files: the labelled train and validation frames, from the
# archives that hold them as text (extended XYZ) or as ASE's own trajectory format, read here
# without ASE or fairchem. The precomputed LMDBs that the docs point training code at are
# LMDBs of *pickled PyTorch Geometric Data objects* (unreadable without torch, and unpickling
# them would execute whatever they name), and they hold the same frames as these archives, plus
# the test splits whose labels OC20 withholds anyway.
#
# Sizes measured with HEAD requests on 2026-11-29: 16 archives, 774 GB compressed, 3.6 TB of text.
#
# Each archive is a tar of many small files (an S2EF pair holds 5,000 frames; a trajectory file
# one relaxation). stream.py reads the tar straight off the download, parses members in worker
# processes and hands ~2 GB batches to insert-batch.sh, each through its own staging table, so a
# batch is either wholly in open_catalyst_frames or not at all. What is loaded is decided from the
# table (the distinct `member` values of a source), so a rerun carries on and never loads a member
# twice. A plain tar is resumed with an HTTP range request from the last loaded member's header;
# a gzip one cannot be entered in the middle, so it is downloaded again from the start with the
# loaded members skipped as they pass (the largest, ODAC23 train, is 248 GB: about 1.5 hours).

OC_BASE="https://dl.fbaipublicfiles.com"
OC_UA="ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)"

# project source split kind compression url-path
# Two of the OC20 S2EF extras are gzip despite their .tar names; the loader checks the magic bytes
# against this column before trusting it.
oc_archives() {
    cat <<'EOF'
OC20 s2ef_train_all train s2ef tar opencatalystproject/data/s2ef_train_all.tar
OC20 s2ef_val_id val_id s2ef tar opencatalystproject/data/s2ef_val_id.tar
OC20 s2ef_val_ood_ads val_ood_ads s2ef tar opencatalystproject/data/s2ef_val_ood_ads.tar
OC20 s2ef_val_ood_cat val_ood_cat s2ef tar opencatalystproject/data/s2ef_val_ood_cat.tar
OC20 s2ef_val_ood_both val_ood_both s2ef tar opencatalystproject/data/s2ef_val_ood_both.tar
OC20 s2ef_rattled train s2ef gzip opencatalystproject/data/s2ef_rattled.tar
OC20 s2ef_md train s2ef gzip opencatalystproject/data/s2ef_md.tar
OC20 is2res_train_trajectories train traj tar opencatalystproject/data/is2res_train_trajectories.tar
OC20 is2res_val_id_trajectories val_id traj tar opencatalystproject/data/is2res_val_id_trajectories.tar
OC20 is2res_val_ood_ads_trajectories val_ood_ads traj tar opencatalystproject/data/is2res_val_ood_ads_trajectories.tar
OC20 is2res_val_ood_cat_trajectories val_ood_cat traj tar opencatalystproject/data/is2res_val_ood_cat_trajectories.tar
OC20 is2res_val_ood_both_trajectories val_ood_both traj tar opencatalystproject/data/is2res_val_ood_both_trajectories.tar
OC20 slab_trajectories - traj tar opencatalystproject/data/slab_trajectories.tar
OC22 oc22_trajectories - ulm gzip opencatalystproject/data/oc22/oc22_trajectories.tar.gz
ODAC23 odac23_extxyz_train train odac gzip large_objects/dac/datasets/extxyz_train.tar.gz
ODAC23 odac23_extxyz_val val odac gzip dac/datasets/extxyz_val.tar.gz
EOF
}

oc_prereqs() {
    ensure_prereqs clickhouse curl pigz python3
    python3 -E -P -c 'import numpy' 2>/dev/null || pip_install numpy
    python3 -E -P -c 'import numpy' || die "numpy could not be installed"
}

OC_ELEMENTS_SQL="arraySort(arrayDistinct(symbols))"

oc_select() {
    local file="$1"
    cat <<EOF
SELECT
    '$OC_PROJECT' AS project, '$OC_SOURCE' AS source, '$OC_SPLIT' AS split,
    system_id, frame, member, member_index, archive_offset,
    length(symbols) AS natoms, symbols,
    $OC_ELEMENTS_SQL AS elements,
    arrayStringConcat(arrayMap(e -> e || toString(countEqual(symbols, e)), elements)) AS formula,
    positions, forces, CAST(move_mask, 'Array(Bool)') AS move_mask, tags, cell, CAST(pbc, 'Array(Bool)') AS pbc,
    energy, toFloat64OrNull(total_energy) AS total_energy, toFloat64OrNull(free_energy) AS free_energy,
    toFloat64OrNull(reference_energy) AS reference_energy,
    CAST(JSONExtract(info, 'Map(String, String)'), 'Map(LowCardinality(String), String)') AS info
FROM file('$file', TSVRaw,
    'member String, member_index UInt32, archive_offset UInt64, system_id String, frame UInt32,
     reference_energy String, energy Float64, total_energy String, free_energy String,
     symbols Array(String), positions Array(Array(Float64)), forces Array(Array(Float64)),
     move_mask Array(UInt8), tags Array(UInt8), cell Array(Array(Float64)), pbc Array(UInt8), info String')
WHERE throwIf(length(positions) != length(symbols) OR length(forces) != length(symbols) OR length(symbols) = 0
              OR (length(move_mask) != 0 AND length(move_mask) != length(symbols))
              OR (length(tags) != 0 AND length(tags) != length(symbols))
              OR length(cell) != 3 OR arrayExists(v -> length(v) != 3, arrayConcat(positions, forces, cell)),
              'an Open Catalyst frame has arrays of mismatched lengths') = 0
EOF
}

oc_tag() { printf '%s' "$1" | tr -c 'A-Za-z0-9_\n' '_'; }

# Called by stream.py, through insert-batch.sh, once per batch: stage, check, move.
oc_insert_batch() {
    local file="$1" frames="$2" members="$3" seq="$4" s n m
    s="$(create_staging open_catalyst_frames "open_catalyst_frames_stage_$(oc_tag "$OC_SOURCE")_$seq")"
    ch_insert_local "$s" "$(oc_select "$file")" \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "$OC_SOURCE batch $seq: the insert failed"; }
    read -r n m < <(ch_query "SELECT count(), uniqExact(member) FROM \`$DB\`.\`$s\`")
    if [ "$n" != "$frames" ] || [ "$m" != "$members" ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"
        die "$OC_SOURCE batch $seq: staged $n frames from $m members, the stream sent $frames from $members"
    fi
    append_from_staging open_catalyst_frames "$s"
    log "$OC_SOURCE batch $seq: $n frames from $m members"
}

# oc_check_meta <source> <dir>: the metadata files stream.py set aside must agree with what is loaded.
# A resumed stream may have passed them already; then there is nothing here, which is fine.
oc_check_meta() {
    local source="$1" dir="$2" bad
    [ -d "$dir" ] || return 0
    # system.txt of slab_trajectories: only the system ids (a bare slab has no adsorption reference),
    # one per trajectory - they must be exactly the systems loaded from that archive.
    if [ -f "$dir/system.txt" ] && ! head -1 "$dir/system.txt" | grep -q ,; then
        ch_query "SELECT DISTINCT system_id FROM \`$DB\`.open_catalyst_frames WHERE source = '$source' FORMAT TSV" > "$dir/loaded.tsv" \
            || die "$source: could not read the loaded systems"
        bad="$(clickhouse local --query "
            SELECT (SELECT count() FROM file('$dir/system.txt', LineAsString, 'id String') WHERE id NOT IN
                        (SELECT id FROM file('$dir/loaded.tsv', TSV, 'id String')))
                 + abs((SELECT uniqExact(id) FROM file('$dir/system.txt', LineAsString, 'id String'))
                       - (SELECT count() FROM file('$dir/loaded.tsv', TSV, 'id String')))")" \
            || die "$source: could not check system.txt"
        [ "$bad" = 0 ] || die "$source: system.txt and the loaded systems differ ($bad)"
        log "$source: system.txt lists exactly the loaded systems ($(grep -c . "$dir/system.txt"))"
    # system.txt: system_id,reference_energy - the oc20_ref.pkl numbers open_catalyst_systems holds.
    elif [ -f "$dir/system.txt" ]; then
        ch_query "SELECT system_id, reference_energy FROM \`$DB\`.open_catalyst_systems
                  WHERE project = 'OC20' AND reference_energy IS NOT NULL FORMAT TSV" > "$dir/ref.tsv" \
            || die "$source: could not read the reference energies"
        bad="$(clickhouse local --query "
            SELECT count() FROM file('$dir/system.txt', CSV, 'system_id String, e Float64') AS t
            LEFT JOIN file('$dir/ref.tsv', TSV, 'system_id String, e Float64') AS s ON s.system_id = t.system_id
            WHERE s.system_id = '' OR abs(s.e - t.e) > 1e-6
            SETTINGS join_use_nulls = 0")" || die "$source: could not check system.txt"
        [ "$bad" = 0 ] || die "$source: $bad system.txt entries disagree with open_catalyst_systems"
        log "$source: system.txt agrees with open_catalyst_systems ($(grep -c . "$dir/system.txt") systems)"
    fi
    # OC22's split lists -> open_catalyst_oc22_splits, replaced whole. Every listed file must be a
    # loaded trajectory.
    if compgen -G "$dir/*_t.txt" >/dev/null; then
        local q expect missing st n
        ch_query "SELECT DISTINCT member, system_id FROM \`$DB\`.open_catalyst_frames
                  WHERE source = '$source' FORMAT TSV" > "$dir/members.tsv" \
            || die "$source: could not read the loaded members"
        q="SELECT t.task AS task, t.split AS split, s.member AS member, s.system_id AS system_id
           FROM (SELECT extract(_file, '_(is2re|s2ef)_t[.]txt\$') AS task, extract(_file, '^(.+)_(?:is2re|s2ef)_t[.]txt\$') AS split, line
                 FROM file('$dir/*_t.txt', LineAsString, 'line String') WHERE line != '') AS t
           LEFT JOIN (SELECT member, system_id, basename(member) AS b
                      FROM file('$dir/members.tsv', TSV, 'member String, system_id String')) AS s ON s.b = t.line"
        read -r expect missing < <(ch_local --query "SELECT count(), countIf(member = '' OR task = '' OR split = '') FROM ($q)") \
            || die "$source: could not read the split lists"
        [ "$missing" = 0 ] || die "$source: $missing entries of the split lists are not loaded trajectories (or not named <split>_<task>_t.txt)"
        st="$(create_staging open_catalyst_oc22_splits)"
        ch_insert_local "$st" "$q" || die "$source: the split insert failed"
        n="$(table_rows "$st")"
        [ "$n" = "$expect" ] || die "open_catalyst_oc22_splits: staged $n of $expect"
        replace_from_staging open_catalyst_oc22_splits "$st"
        log "open_catalyst_oc22_splits: $n entries from $(compgen -G "$dir/*_t.txt" | wc -l) lists"
    fi
}

# oc_load_archive <project> <source> <split> <kind> <compression> <path>
oc_load_archive() {
    local project="$1" source="$2" split="$3" kind="$4" comp="$5" path="$6"
    local url hdr len mod tag work have offset magic stats members frames readme stated
    [ "$split" != - ] || split=""
    url="$OC_BASE/$path"
    hdr="$(curl -fsSI -A "$OC_UA" --retry 5 "$url")" || die "$source: HEAD $url failed"
    len="$(awk 'tolower($1) == "content-length:" {gsub("\r", ""); print $2}' <<<"$hdr")"
    mod="$(awk 'tolower($1) == "last-modified:" {$1 = ""; gsub("\r", ""); sub(/^ /, ""); print}' <<<"$hdr")"
    [ -n "$len" ] || die "$source: no Content-Length for $url"
    if [ -z "${OC_MAX_MEMBERS:-}" ] && [ "$(ch_query "SELECT count() FROM \`$DB\`.open_catalyst_archives FINAL
                      WHERE source = '$source' AND content_length = $len")" != 0 ]; then
        log "$source: already loaded"
        return 0
    fi
    magic="$(curl -fsS -A "$OC_UA" -r 0-1 "$url" | od -An -tx1 | tr -d ' \n')"
    case "$comp:$magic" in
        gzip:1f8b) ;;
        tar:1f8b) die "$source: listed as a plain tar but the server sends gzip" ;;
        gzip:*) die "$source: listed as gzip but starts with $magic" ;;
    esac

    tag="$(oc_tag "$source")"
    work="$WORK_DIR/$tag"

    # THE CDN BREAKS OFF LONG TRANSFERS. On 2026-11-29 omat24, from the same host, lost a stream
    # roughly every ten minutes (HTTP/2 PROTOCOL_ERROR, or a body that just ended), and the
    # largest archives here take hours. Two remedies, by compression:
    #
    # - gzip cannot be entered in the middle, so a broken stream used to mean starting again from
    #   byte zero - and odac23_extxyz_train (248 GB) could never have finished. A gzip archive is
    #   downloaded to local disk first, with byte-range resume, and read from there; it is deleted
    #   once recorded. The sidecar names the size and date it belongs to, so a re-release is not
    #   appended to an old partial file. It refuses to start without the space plus a margin.
    # - a plain tar resumes where stream.py says it safely can (the resume file, written after each
    #   batch is in), so a break costs only the batch in flight. The stream is simply restarted
    #   from there, up to OC_STREAM_TRIES times. Not from the last loaded member's offset: S2EF
    #   halves are not always adjacent, and that lost four s2ef_train_all members (see stream.py).
    #   The file is named for the archive's size, so a re-release does not inherit it.
    local src="" st tries=0 size free resume="$WORK_DIR/$tag.resume.$len" meta="$WORK_DIR/$tag.meta"
    if [ "$comp" = gzip ]; then
        src="$WORK_DIR/$tag.gz"
        if [ "$(cat "$src.src" 2>/dev/null)" != "$len $mod" ]; then
            rm -f "$src"
            printf '%s\n' "$len $mod" > "$src.src"
        fi
        while :; do
            size="$(stat -c %s "$src" 2>/dev/null || echo 0)"
            [ "$size" -lt "$len" ] || break
            free="$(df --output=avail -B1 "$WORK_DIR" | tail -1)"
            [ "$free" -gt $((len - size + ${OC_DISK_MARGIN_GB:-30} * 1000000000)) ] \
                || die "$source: needs $(((len - size) / 1000000000)) GB more on $WORK_DIR plus a ${OC_DISK_MARGIN_GB:-30} GB margin, has $((free / 1000000000)) GB"
            tries=$((tries + 1))
            [ "$tries" -le "${OC_DOWNLOAD_TRIES:-100}" ] \
                || die "$source: the download is stuck at $size of $len bytes after $((tries - 1)) attempts"
            if [ "$tries" = 1 ]; then log "$source: downloading $url ($((len / 1000000)) MB) from byte $size"
            else log "$source: the download broke off at $size of $len bytes; resuming"; sleep 15; fi
            curl -fsS --http1.1 -A "$OC_UA" -C - --speed-limit 1000000 --speed-time 300 -o "$src" "$url" || true
        done
        [ "$size" = "$len" ] || die "$source: downloaded $size bytes, the server said $len"
    fi

    export OC_PROJECT="$project" OC_SOURCE="$source" OC_SPLIT="$split"
    tries=0
    while :; do
        # A batch insert left running by the attempt before would race the staging drop below.
        while pgrep -f "insert-batch.sh $work/" >/dev/null; do sleep 5; done
        # Keep any README the attempt before read; the resumed stream starts past it.
        if compgen -G "$work/README.*" >/dev/null; then
            mkdir -p "$WORK_DIR/$tag.readmes"
            for f in "$work"/README.*; do cp "$f" "$WORK_DIR/$tag.readmes/$tries.$(basename "$f")"; done
        fi
        rm -rf "$work"; mkdir -p "$work"
        for s in $(ch_query "SELECT name FROM system.tables WHERE database = '$DB' AND name LIKE 'open\\_catalyst\\_frames\\_stage\\_${tag}\\_%'"); do
            ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\` $DROP_LIMITS"
        done
        ch_query "SELECT DISTINCT member FROM \`$DB\`.open_catalyst_frames WHERE project = '$project' AND source = '$source'" > "$work/done"
        have="$(grep -c . "$work/done" || true)"
        offset=0
        if [ "$comp" = tar ] && [ -s "$resume" ]; then
            offset="$(cat "$resume")"
        elif [ "$comp" = tar ] && [ "$have" -gt 0 ] && [ "$kind" != s2ef ]; then
            # One member per file, nothing to pair: the last loaded member is a safe place. An S2EF
            # archive without a resume file starts from the top; loaded members are skipped.
            offset="$(ch_query "SELECT max(archive_offset) FROM \`$DB\`.open_catalyst_frames WHERE project = '$project' AND source = '$source'")"
        fi
        log "$source: $have members already loaded, reading $url ($((len / 1000000)) MB) from byte $offset"

        set +e
        if [ "$comp" = gzip ]; then
            pigz -dc "$src" \
                | python3 -E -P "$DATASET_DIR/stream.py" --kind "$kind" --workdir "$work" --done "$work/done" \
                    --base-offset 0 --procs "${OC_PROCS:-4}" --batch-bytes "${OC_BATCH_BYTES:-2147483648}" \
                    --meta-dir "$meta" \
                    ${OC_MAX_MEMBERS:+--max-members "$OC_MAX_MEMBERS"} \
                    --insert bash "$DATASET_DIR/insert-batch.sh" > "$work/stats"
            st=("${PIPESTATUS[@]}")
        else
            curl -fsS --http1.1 -A "$OC_UA" --speed-limit 1000000 --speed-time 300 -r "$offset-" "$url" \
                | python3 -E -P "$DATASET_DIR/stream.py" --kind "$kind" --workdir "$work" --done "$work/done" \
                    --base-offset "$offset" --procs "${OC_PROCS:-4}" --batch-bytes "${OC_BATCH_BYTES:-2147483648}" \
                    --resume-file "$resume" --meta-dir "$meta" \
                    ${OC_MAX_MEMBERS:+--max-members "$OC_MAX_MEMBERS"} \
                    --insert bash "$DATASET_DIR/insert-batch.sh" > "$work/stats"
            st=("${PIPESTATUS[@]}")
        fi
        set -e
        # With --max-members python stops early and the reader dies of SIGPIPE; that is the smoke test.
        [ -z "${OC_MAX_MEMBERS:-}" ] || { [ "${st[1]}" = 0 ] || die "$source: stream.py failed (exit ${st[1]})"; break; }
        if [ "$comp" = gzip ] && [ "${st[0]}" != 0 ]; then
            rm -f "$src" "$src.src"
            die "$source: the downloaded archive does not decompress (pigz ${st[0]}); deleted it, rerun to fetch it again"
        fi
        # curl failing is the network: the parser then saw a short tar and failed too, which is
        # expected. The parser failing while curl succeeded is a real error.
        if [ "$comp" = tar ] && [ "${st[0]}" != 0 ]; then
            tries=$((tries + 1))
            [ "$tries" -le "${OC_STREAM_TRIES:-50}" ] \
                || die "$source: the stream broke off $tries times (curl ${st[0]}); rerun to resume"
            log "$source: the stream broke off (curl ${st[0]}, stream.py ${st[1]}); resuming, attempt $((tries + 1))"
            sleep 15
            continue
        fi
        [ "${st[1]}" = 0 ] || die "$source: stream.py failed (exit ${st[1]}); rerun to resume"
        break
    done
    stats="$(cat "$work/stats")"
    log "$source: $(jq -c 'del(.readme)' <<<"$stats")"
    [ -z "${OC_MAX_MEMBERS:-}" ] || return 0
    [ "$(jq '.other_members | length' <<<"$stats")" = 0 ] || die "$source: the archive holds files the loader does not know: $(jq -c '.other_members[:10]' <<<"$stats")"
    [ "$(jq '.unpaired | length' <<<"$stats")" = 0 ] || die "$source: S2EF files without their other half: $(jq -c '.unpaired' <<<"$stats")"
    oc_check_meta "$source" "$meta"

    read -r members frames < <(ch_query "SELECT uniqExact(member), count() FROM \`$DB\`.open_catalyst_frames WHERE project = '$project' AND source = '$source'")
    readme="$(jq -r '.readme | to_entries | map(.value) | join("\n\n")' <<<"$stats")"
    # A resumed stream only sees the README if it had not been passed yet: take the copy an earlier
    # attempt of this run kept, or else the one recorded before.
    if [ -z "$readme" ] && compgen -G "$WORK_DIR/$tag.readmes/*" >/dev/null; then
        readme="$(cat "$WORK_DIR/$tag.readmes"/*)"
    fi
    if [ -z "$readme" ]; then
        readme="$(ch_query "SELECT readme FROM \`$DB\`.open_catalyst_archives FINAL WHERE source = '$source' FORMAT TSVRaw")" || true
    fi
    # The S2EF READMEs state the frame count: "... with a total of 999866 structures."
    stated="$(grep -oE 'total of [0-9]+ (structures|frames)' <<<"$readme" | grep -oE '[0-9]+' | head -1)" || true
    if [ -n "$stated" ] && [ "$stated" != "$frames" ]; then
        die "$source: $frames frames in the table, its README states $stated"
    fi
    printf '%s\n' "$readme" > "$work/readme.txt"
    ch_insert_local open_catalyst_archives "
        SELECT '$project' AS project, '$source' AS source, '$url' AS url, $len AS content_length,
               '$mod' AS last_modified, $members AS members, $frames AS frames,
               (SELECT * FROM file('$work/readme.txt', RawBLOB)) AS readme, now() AS loaded_at"
    log "$source: complete, $frames frames from $members members"
    rm -rf "$work" "$WORK_DIR/$tag.readmes" "$meta"
    rm -f "$WORK_DIR/$tag".resume.*
    [ -z "$src" ] || rm -f "$src" "$src.src"
}

# The four mapping pickles -> open_catalyst_systems, replaced whole (1.3 M rows, ~300 MB to fetch).
oc_load_systems() {
    local d="$WORK_DIR/systems" f n expect s
    mkdir -p "$d"
    for f in opencatalystproject/data/oc20_data_mapping.pkl opencatalystproject/data/mapping_adslab_slab.pkl \
             opencatalystproject/data/oc22/oc20_ref.pkl opencatalystproject/data/oc22/oc22_metadata.pkl; do
        curl -fsS -A "$OC_UA" --retry 5 "$OC_BASE/$f" -o "$d/$(basename "$f")" || die "could not fetch $f"
    done
    python3 -E -P "$DATASET_DIR/systems.py" "$d/oc20_data_mapping.pkl" "$d/mapping_adslab_slab.pkl" \
        "$d/oc20_ref.pkl" "$d/oc22_metadata.pkl" > "$d/systems.jsonl" 2> "$d/systems.log" \
        || die "systems.py failed: $(cat "$d/systems.log")"
    expect="$(grep -c . "$d/systems.jsonl")"
    s="$(create_staging open_catalyst_systems)"
    ch_insert_local "$s" "SELECT * FROM file('$d/systems.jsonl', JSONEachRow,
        'project String, system_id String, sid Nullable(UInt32), split String, bulk_id String, bulk_mpid String,
         bulk_symbols String, ads_id Nullable(UInt16), ads_symbols String, nads Nullable(UInt8),
         miller_index Array(Int8), shift Nullable(Float64), top Nullable(Bool), adsorption_site Array(Array(Float64)),
         material_class Nullable(UInt8), anomaly Nullable(UInt8), slab_system_id String, reference_energy Nullable(Float64)')" \
        || die "the systems insert failed"
    n="$(table_rows "$s")"
    [ "$n" = "$expect" ] || die "open_catalyst_systems: staged $n of $expect"
    replace_from_staging open_catalyst_systems "$s"
    log "open_catalyst_systems: $n systems ($(cat "$d/systems.log"))"
    rm -rf "$d"
}

# Every archive, OC_JOBS at a time (default 2), smallest first. OC_ONLY=<source>[,<source>] narrows
# it for tests; OC_MAX_MEMBERS=<n> stops each archive after n new members (smoke tests only).
oc_run() {
    local jobs="${OC_JOBS:-2}" list sized missing
    if [ -z "${OC_ONLY:-}" ] || [ "${OC_ONLY:-}" = systems ]; then
        oc_load_systems
        [ "${OC_ONLY:-}" != systems ] || return 0
    fi
    list="$(oc_archives | awk -v only="${OC_ONLY:-}" '
        BEGIN { n = split(only, o, ","); for (i = 1; i <= n; i++) want[o[i]] = 1 }
        only == "" || ($2 in want)')"
    [ -n "$list" ] || die "no archives selected"
    # Smallest first, so that the validation sets are in and checkable early.
    sized="$(while read -r project source split kind comp path; do
        printf '%s %s %s %s %s %s %s\n' "$(curl -fsSI -A "$OC_UA" "$OC_BASE/$path" | awk 'tolower($1) == "content-length:" {gsub("\r", ""); print $2}')" \
            "$project" "$source" "$split" "$kind" "$comp" "$path"
    done <<<"$list" | sort -n | cut -d' ' -f2-)"
    # Up to OC_PASSES passes, each over the archives not yet recorded in open_catalyst_archives:
    # the CDN breaks off a long download now and then (omat24 lost four of eleven tarballs to it on
    # 2026-11-29), and every archive resumes, so another pass is the cure. Only the pending ones,
    # because a complete archive would otherwise be streamed through again.
    local pending="$sized" pass passes="${OC_PASSES:-3}"
    for ((pass = 1; pass <= passes; pass++)); do
        printf '%s\n' "$pending" | DATASETS_NO_LOCK=1 xargs -P "$jobs" -L 1 "$SCRIPT_PATH" --unit \
            || warn "at least one archive failed in pass $pass of $passes; see above"
        pending="$(while read -r project source rest; do
            [ "$(ch_query "SELECT count() FROM \`$DB\`.open_catalyst_archives FINAL WHERE source = '$source'")" != 0 ] \
                || echo "$project $source $rest"
        done <<<"$sized")"
        [ -n "$pending" ] && [ -z "${OC_MAX_MEMBERS:-}" ] || break
        [ "$pass" = "$passes" ] || log "pass $pass left $(grep -c . <<<"$pending") archive(s) incomplete; resuming them"
    done
    missing="$(awk 'NF {print $2}' <<<"$pending")"
    [ -z "$missing" ] || [ -n "${OC_MAX_MEMBERS:-}" ] || die "not complete: $(echo $missing)"
    log "done"
}

# For the update: a release archive whose size or date changed on the server is a re-release,
# which needs a person (its old rows have to go before it is loaded again).
oc_check_release() {
    local changed="" source len mod url h l m
    while IFS=$'\t' read -r source len mod url; do
        h="$(curl -fsSI -A "$OC_UA" --retry 3 "$url")" || { warn "$source: HEAD failed"; continue; }
        l="$(awk 'tolower($1) == "content-length:" {gsub("\r", ""); print $2}' <<<"$h")"
        m="$(awk 'tolower($1) == "last-modified:" {$1 = ""; gsub("\r", ""); sub(/^ /, ""); print}' <<<"$h")"
        [ "$l" = "$len" ] && [ "$m" = "$mod" ] || changed="$changed $source"
    done < <(ch_query "SELECT source, content_length, last_modified, url FROM \`$DB\`.open_catalyst_archives FINAL FORMAT TSVRaw")
    [ -z "$changed" ] || die "archives changed on the server since they were loaded (a re-release?):$changed"
}
