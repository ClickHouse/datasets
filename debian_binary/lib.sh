# debian_binary: every file of every binary package of Debian unstable for amd64, bytes included.
#
# The companion of `debian`, which is the source. 79,642 .debs on 2026-12-01 - the amd64 ones and
# the architecture-independent ones - 166.7 GB as published and about 740 GB installed. Every tar
# member of every .deb is a row, its content a String cut at 1 GiB.
#
# amd64 only, for now. The other eight release architectures are another ~75 GB of .debs each
# (arm64: 144 GB including arch:all); `architecture` is in the key of both tables, so adding one
# is DEB_ARCHES and a reload, not a schema change.
#
# DEB_MIRROR is deb.debian.org, the CDN in front of the mirror network, at six streams - the same
# politeness as the source loader, and the same rule: never a volunteer mirror.

DEB_MIRROR="${DEB_MIRROR:-https://deb.debian.org/debian}"
DEB_SUITE="${DEB_SUITE:-sid}"
DEB_COMPONENTS="${DEB_COMPONENTS:-main contrib non-free non-free-firmware}"
DEB_ARCHES="${DEB_ARCHES:-amd64}"
DEB_UA="${DEB_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
export DEB_MIRROR DEB_UA
DEB_JOBS="${DEB_JOBS:-6}"
# A chunk is cut by .deb bytes, not by package count: the archive runs from 1 KB
# transitional packages to qgis-api-doc's 3.2 GB, so a fixed count would be anything from a few
# megabytes to tens of gigabytes. Two gigabytes of .debs is about ten unpacked on local disk on
# the way through, and one insert.
DEB_CHUNK_BYTES="${DEB_CHUNK_BYTES:-2000000000}"

DEB_FILE_COLUMNS="package, version, architecture, member, path, type, mode, uid, gid, owner_name,
                  group_name, mtime, size, link_target, head, content, sha256"

# debian_binary_indexes <dir> -> prints "<component>:<path>" per Packages file, and writes
# <dir>/translations.list
debian_binary_indexes() {
    local dir="$1" c a url out specs=()
    mkdir -p "$dir"
    : > "$dir/translations.list"
    for c in $DEB_COMPONENTS; do
        for a in $DEB_ARCHES all; do
            url="$DEB_MIRROR/dists/$DEB_SUITE/$c/binary-$a/Packages.xz"
            out="$dir/Packages.$c.$a"
            curl -fsSL --max-time 300 -A "$DEB_UA" "$url" -o "$out.xz" || die "could not fetch $url"
            xz -dcf "$out.xz" > "$out" || die "could not decompress $out.xz"
            specs+=("$c:$out")
        done
        # Only .bz2 is published, not .xz.
        url="$DEB_MIRROR/dists/$DEB_SUITE/$c/i18n/Translation-en.bz2"
        out="$dir/Translation-en.$c"
        curl -fsSL --max-time 300 -A "$DEB_UA" "$url" -o "$out.bz2" || die "could not fetch $url"
        bzip2 -dcf "$out.bz2" > "$out" || die "could not decompress $out.bz2"
        echo "$out" >> "$dir/translations.list"
    done
    printf '%s\n' "${specs[@]}"
}

# The same order-independent fingerprint as the source loader, over (package, version,
# architecture). Only packages whose .deb was actually read count on the live side.
debian_binary_fingerprint() {
    python3 -I -c "
import json, sys
for line in open(sys.argv[1], encoding='utf-8'):
    d = json.loads(line)
    print(d['package'] + '\t' + d['version'] + '\t' + d['architecture'])
" "$1" | chl --query "SELECT groupBitXor(cityHash64(c1, c2, c3)) FROM table" \
             --input-format TabSeparated --structure 'c1 String, c2 String, c3 String' \
             --output-format TSVRaw
}

debian_binary_live_fingerprint() {
    table_exists debian_binary_packages || { echo 0; return; }
    ch_query "SELECT ifNull(groupBitXor(cityHash64(package, version, architecture)), 0)
              FROM \`$DB\`.debian_binary_packages WHERE entries > 0"
}

debian_binary_py() { python3 -I "$DATASET_DIR/chunks.py" "$@"; }

debian_binary_run() {
    local s_files s_packages pin="$STATE_DIR/index" rows man chunk id done_rows staged
    local n i total pending orphans expected before after

    # THE INDEX IS PINNED FOR AS LONG AS THE STAGING TABLE EXISTS. sid's indexes are regenerated
    # four times a day, and the chunks a resumed run skips are only the same chunks if they are
    # cut from the same index. A load that started fresh fetches a fresh index; one that resumes
    # keeps the index it started with, and the next scheduled run catches up.
    s_files=debian_binary_files_staging
    if ! table_exists "$s_files"; then
        rm -rf "$pin"
    fi
    if [ ! -s "$pin/manifest.jsonl" ]; then
        rm -rf "$pin"; mkdir -p "$pin/done"
        log "fetching the binary indexes for $DEB_SUITE ($DEB_ARCHES + all)"
        mapfile -t specs < <(debian_binary_indexes "$pin/dists")
        local tr=()
        while IFS= read -r f; do tr+=(--translation "$f"); done < "$pin/dists/translations.list"
        python3 -I "$DATASET_DIR/parse_packages.py" --rows "$pin/packages.jsonl.tmp" \
            --manifest "$pin/manifest.jsonl.tmp" "${tr[@]}" "${specs[@]}" >&2
        mv "$pin/packages.jsonl.tmp" "$pin/packages.jsonl"
        # Smoke tests only. The dataset is the archive, not a corner of it.
        if [ -n "${DEB_LIMIT:-}" ]; then
            warn "DEB_LIMIT=$DEB_LIMIT: loading a sample, not the dataset"
            debian_binary_py sample "$pin/manifest.jsonl.tmp" "$DEB_LIMIT" > "$pin/manifest.jsonl.s"
            mv "$pin/manifest.jsonl.s" "$pin/manifest.jsonl.tmp"
        fi
        mv "$pin/manifest.jsonl.tmp" "$pin/manifest.jsonl"
        if [ "$(debian_binary_fingerprint "$pin/manifest.jsonl")" = "$(debian_binary_live_fingerprint)" ] \
                && [ "${DEB_FORCE:-0}" != 1 ]; then
            log "the archive is unchanged since the last load; nothing to do"
            rm -rf "$pin"
            return 0
        fi
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s_files\` $DROP_LIMITS"
    else
        log "resuming against the index pinned at $(date -u -r "$pin/manifest.jsonl" +%FT%TZ)"
    fi
    rows="$pin/packages.jsonl"; man="$pin/manifest.jsonl"
    table_exists "$s_files" || create_staging debian_binary_files "$s_files" >/dev/null

    # Cut once, from the pinned manifest, so the cut is the same on every resume.
    if [ ! -d "$pin/chunks" ]; then
        mkdir -p "$pin/chunks.tmp"
        debian_binary_py cut "$man" "$pin/chunks.tmp" "$DEB_CHUNK_BYTES"
        mv "$pin/chunks.tmp" "$pin/chunks"
    fi
    total="$(ls "$pin/chunks" | wc -l)"

    # MERGES STAY OFF UNTIL THE SWAP. A chunk's parts then remain its own, so a failed or
    # interrupted insert is undone exactly, by part name, with drop_parts_of - and only that.
    # The first version undid it with ALTER DELETE, which on 2026-12-01 queued behind sixty-four
    # merges of other datasets and would then have visited all 127 parts, 157 GiB, to remove
    # 5,232 rows. compact_staging starts them again before the swap. A writer restart turns them
    # back on, which is why the mutation is still here as the fallback.
    ch_query "SYSTEM STOP MERGES \`$DB\`.\`$s_files\`"

    # ROWS NOBODY ACCOUNTED FOR. Chunks go in one at a time, in order, and a chunk's marker is
    # written only after its rows are verified, so the staging table should hold exactly the sum
    # of the markers. Anything more is the chunk whose insert was in flight when the last run
    # died - named in $pin/inflight - and is removed before that chunk is done again. Without
    # this, a run killed mid-insert would load that chunk twice.
    done_rows=0
    if compgen -G "$pin/done/*" >/dev/null; then done_rows="$(debian_binary_py entries "$pin/done"/*)"; fi
    staged="$(table_rows "$s_files")"
    orphans=$((staged - done_rows))
    [ "$orphans" -ge 0 ] || die "$s_files holds $staged rows but the markers account for $done_rows; refusing to guess"
    if [ "$orphans" -gt 0 ]; then
        warn "$s_files: $orphans row(s) no chunk marker accounts for; removing them"
        if [ -s "$pin/inflight" ]; then
            drop_parts_of "$s_files" "$(cat "$pin/inflight")"
            staged="$(table_rows "$s_files")"
        fi
        if [ "$staged" != "$done_rows" ]; then
            for chunk in "$pin/chunks"/c*.jsonl; do
                [ -e "$pin/done/$(basename "$chunk")" ] || break
            done
            warn "$s_files: the parts were merged; deleting the rows of $(basename "$chunk") by key, which rewrites the parts that hold them"
            ch_query "ALTER TABLE \`$DB\`.\`$s_files\` DELETE
                      WHERE (package, version, architecture) IN ($(debian_binary_py keys "$chunk"))
                      SETTINGS mutations_sync = 2" --max_query_size 100000000 \
                || die "$s_files: could not remove the half-inserted chunk"
            staged="$(table_rows "$s_files")"
        fi
        [ "$staged" = "$done_rows" ] \
            || die "$s_files: $staged rows after the cleanup, the markers account for $done_rows"
    fi
    rm -f "$pin/inflight"

    pending="$(for chunk in "$pin/chunks"/c*.jsonl; do
        [ -e "$pin/done/$(basename "$chunk")" ] || echo "$chunk"; done | grep -c . || true)"
    log "$pending of $total chunk(s) to fetch, $DEB_JOBS .debs at a time"
    i=0
    for chunk in "$pin/chunks"/c*.jsonl; do
        id="$(basename "$chunk")"
        [ ! -e "$pin/done/$id" ] || continue
        i=$((i + 1))
        rm -rf "$WORK_DIR/chunk"; mkdir -p "$WORK_DIR/chunk"
        DEB_JOBS="$DEB_JOBS" python3 -I "$DATASET_DIR/fetch.py" --manifest "$chunk" \
            --out "$WORK_DIR/chunk/rb" --summary "$WORK_DIR/chunk/summary.jsonl" --jobs "$DEB_JOBS" \
            || die "$id: the fetch failed"
        expected="$(debian_binary_py entries "$WORK_DIR/chunk/summary.jsonl")"
        before="$(table_rows "$s_files")"
        # THE INSERT IS RETRIED, NOT THE RUN. R2 fails a multipart upload now and then - chunk 61
        # of the first load died on "Multipart upload failed with a transient error (InvalidPart),
        # retries 4" - and the parts the failed attempt had already committed are dropped by
        # query id before the next attempt. The id is written down first, so a run killed in the
        # middle leaves the next run the name of what to drop.
        local attempt qid
        for attempt in 1 2 3; do
            qid="debian_binary-${id%.jsonl}-$(date +%s)-$attempt"
            printf '%s' "$qid" > "$pin/inflight"
            if [ "$expected" = 0 ]; then
                break
            fi
            # A byte cap on the parsed blocks, or one block of a hundred thousand small files
            # and a few big ones is gigabytes on the writer (blast nt, 2026-11-30). A single
            # 1 GiB file is still one block of its own, which is the floor.
            if find "$WORK_DIR/chunk/rb" -name '*.rb' -print0 | sort -z | xargs -0 cat \
                | ch --query_id "$qid" \
                     --input_format_max_block_size_bytes 67108864 --max_insert_block_size 100000 \
                     --query "INSERT INTO \`$DB\`.\`$s_files\` ($DEB_FILE_COLUMNS) FORMAT RowBinary"; then
                break
            fi
            warn "$id: insert attempt $attempt failed; dropping its parts"
            drop_parts_of "$s_files" "$qid"
            [ "$(table_rows "$s_files")" = "$before" ] \
                || die "$id: could not undo the failed insert attempt"
            [ "$attempt" -lt 3 ] || die "$id: the insert failed three times"
            sleep 60
        done
        after="$(table_rows "$s_files")"
        [ $((after - before)) = "$expected" ] \
            || die "$id: inserted $((after - before)) rows, the fetch wrote $expected"
        mv "$WORK_DIR/chunk/summary.jsonl" "$pin/done/$id"
        rm -f "$pin/inflight"
        rm -rf "$WORK_DIR/chunk"
        log "chunk $i of $pending ($id): $(printf "%'d" "$expected") entries, $(printf "%'d" "$after") staged"
    done

    # THE INDEX IS THE ONLY INDEPENDENT WITNESS. debian_binary_files is written by the pass that
    # read the .debs, so it cannot know what it failed to read; the summaries can, because every
    # package the index listed gets a summary line, with an error if it did not load. A package
    # that 404s is one dinstall removed from the pool after the index was pinned, and a long
    # resumed load collects a few of those. Many more means something is wrong.
    local missing
    missing="$(debian_binary_py missing "$pin/done"/*)"
    log "$missing of $(grep -c . "$man") .deb(s) could not be read"
    [ "${missing:-999999}" -le "${DEB_MAX_MISSING:-200}" ] \
        || die "$missing .debs did not load; the load is short, refusing to swap"

    log "building the package table from the index and what was read"
    s_packages="$(create_staging debian_binary_packages)"
    debian_binary_py merge "$rows" "$pin/done"/* > "$WORK_DIR/packages.jsonl"
    ch --query "INSERT INTO \`$DB\`.\`$s_packages\`
        SELECT * REPLACE (unhex(deb_sha256) AS deb_sha256)
        FROM input('package String, version String, architecture String, component String,
                    source String, source_version String, section String, priority String,
                    essential Bool, protected Bool, multi_arch String, maintainer String,
                    homepage String, installed_size UInt64, deb_size UInt64, deb_sha256 String,
                    filename String, depends Array(String), pre_depends Array(String),
                    recommends Array(String), suggests Array(String), enhances Array(String),
                    breaks Array(String), conflicts Array(String), replaces Array(String),
                    provides Array(String), built_using Array(String),
                    static_built_using Array(String), tags Array(String), synopsis String,
                    description String, extra Map(String, String), deb_members Array(String),
                    entries UInt32, files UInt32, bytes UInt64, truncated_files UInt32')
        FORMAT JSONEachRow" < "$WORK_DIR/packages.jsonl"
    rm -f "$WORK_DIR/packages.jsonl"

    # Both totals, measured independently, before anything is swapped.
    local in_packages in_files
    in_packages="$(ch_query "SELECT sum(entries) FROM \`$DB\`.\`$s_packages\`")"
    in_files="$(table_rows "$s_files")"
    [ "$in_packages" = "$in_files" ] \
        || die "the package table accounts for $in_packages entries and the files table holds $in_files"

    replace_from_staging debian_binary_files "$s_files"
    replace_from_staging debian_binary_packages "$s_packages"
    rm -rf "$pin"
    log "loaded $(printf "%'d" "$(table_rows debian_binary_files)") entries from $(table_rows debian_binary_packages) binary packages"
}
