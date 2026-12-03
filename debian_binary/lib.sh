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

################################################################################
# ELF metadata: debian_binary_elf and its detail tables, read out of debian_binary_files
################################################################################
#
# A second pass over what the first one loaded, never over the network: every ELF file, every
# static library (.a) and every compressed kernel module (.ko.xz) in debian_binary_files goes
# through elf_meta.py, and what it reads goes into eight tables keyed by the SHA-256 of each ELF
# object. See elf_meta.py for what is read and why it is safe to read it.
#
# Distinct contents only: a file shipped by twenty packages is parsed once. The candidates are
# listed once, pinned, and cut into chunks by bytes; ELF_JOBS chunks are read in parallel, each
# by its own sandboxed parser fed by its own query, and each insert is recorded by query id so
# that a failed one is undone exactly. Merges stay off on the staging tables until the swap, for
# the same reason as in debian_binary_run.

ELF_TABLES="debian_binary_elf debian_binary_elf_sections debian_binary_elf_segments
            debian_binary_elf_dynamic debian_binary_elf_symbols debian_binary_elf_notes
            debian_binary_elf_dwarf_units debian_binary_archive_members"
ELF_JOBS="${ELF_JOBS:-8}"
ELF_CHUNK_BYTES="${ELF_CHUNK_BYTES:-2000000000}"
# Address space of one parser. A 1 GiB object is a 1 GiB string and a 1 GiB BytesIO view, and
# the DWARF of a debug file is decompressed and copied section by section on top of that.
ELF_MEMORY_BYTES="${ELF_MEMORY_BYTES:-$((8 << 30))}"
PYELFTOOLS="pyelftools==0.33 --hash=sha256:f215ad5f47d3f1373a21496a6c9e0707c622840d0622f23ff7ce08678b020036"

# What is a candidate, and what kind. head is the first 64 bytes; .ko.xz is the one compressed
# wrapper of ELF the archive has in numbers (9,442 kernel modules on 2026-12-03).
ELF_CANDIDATES="member = 'data' AND type = 'file'
    AND (startsWith(head, '\x7fELF') OR startsWith(head, '!<arch>\n')
         OR (endsWith(path, '.ko.xz') AND startsWith(head, '\xfd7zXZ\0')))"
ELF_KIND="multiIf(startsWith(head, '!<arch>\n'), 'ar', startsWith(head, '\xfd7zXZ\0'), 'xz', 'elf')"

elf_out_name() {
    case "$1" in
        debian_binary_elf) echo elf ;;
        debian_binary_archive_members) echo archive_members ;;
        *) echo "${1#debian_binary_elf_}" ;;
    esac
}

# pyelftools in a directory of its own, from a wheel checked against its published hash: the
# parser's one dependency is pinned by content, not by whatever pip resolves on the day.
elf_python_lib() {
    local d="$DATASETS_STATE_DIR/$DATASET/pyelftools-0.33" req
    if [ ! -d "$d/elftools" ]; then
        ensure_prereqs python3 pip
        rm -rf "$d.tmp"
        req="$d.req"
        echo "$PYELFTOOLS" > "$req"
        pip3 install -q --no-deps --only-binary :all: --require-hashes --target "$d.tmp" -r "$req" >&2 \
            || die "could not install $PYELFTOOLS"
        rm -f "$req"
        mv "$d.tmp" "$d"
    fi
    echo "$d"
}

# elf_sandbox <lib> <out dir> <claims dir> <chunk id>   (RowBinary on stdin)
#
# bubblewrap: new user, network, PID, IPC, UTS, mount and cgroup namespaces, no capabilities,
# no further namespaces from inside; /usr read-only and nothing else of the host - no /home, no
# /etc, no config.env, no ClickHouse. The parser can write only to its output directory and the
# shared claims directory. prlimit caps its address space.
elf_sandbox() {
    local lib="$1" out="$2" claims="$3" id="$4"
    prlimit --as="$ELF_MEMORY_BYTES" --core=0 -- \
    bwrap --unshare-all --unshare-user --disable-userns --die-with-parent --new-session \
          --cap-drop ALL \
          --ro-bind /usr /usr --symlink usr/lib /lib --symlink usr/lib64 /lib64 \
          --symlink usr/bin /bin \
          --ro-bind "$DATASET_DIR/elf_meta.py" /app/elf_meta.py --ro-bind "$lib" /app/lib \
          --bind "$out" /out --bind "$claims" /claims \
          --proc /proc --dev /dev --tmpfs /tmp --clearenv --setenv PATH /usr/bin \
          ${ELF_OBJECT_SECONDS:+--setenv ELF_OBJECT_SECONDS "$ELF_OBJECT_SECONDS"} \
          ${ELF_DWARF:+--setenv ELF_DWARF "$ELF_DWARF"} \
          -- python3 -I /app/elf_meta.py --lib /app/lib --out /out --claims /claims --chunk "$id"
}

# What the tables were built from, and by what: the parser's own hash with the set of distinct
# candidate contents. The same fingerprint means a rebuild would produce the same rows.
elf_fingerprint() {
    local code input
    code="$({ cat "$DATASET_DIR/elf_meta.py"; echo "$PYELFTOOLS"; } | sha256sum | cut -c1-16)"
    input="$(ch_query "SELECT groupBitXor(cityHash64(sha256)), count()
                       FROM (SELECT DISTINCT sha256 FROM \`$DB\`.debian_binary_files WHERE $ELF_CANDIDATES)" \
             | tr '\t' '-')"
    echo "$code-$input"
}

# elf_summary_field <python expression over d> <summary.json>...   -> the sum over the files
elf_summary_field() {
    local expr="$1"; shift
    python3 -I -c "
import json, sys
print(sum((lambda d: $expr)(json.load(open(p))) for p in sys.argv[1:]))" "$@"
}

# debian_binary_elf_chunk <pin> <chunk file> <lib>
debian_binary_elf_chunk() {
    local pin="$1" chunk="$2" lib="$3" id w n inputs t f expected qid attempt got st
    id="$(basename "$chunk" .tsv)"
    w="$WORK_DIR/elf-$id"
    rm -rf "$w"; mkdir -p "$w/out"
    n="$(grep -c . "$chunk")"
    # The keys go as external data, and the IN on the whole primary key reads the content of
    # exactly these files. RowBinary out, straight into the sandbox; nothing touches disk.
    set +e
    ch --external --file="$chunk" --name=keys \
       --structure='package String, version String, architecture String, path String' \
       --query "SELECT sha256, size, $ELF_KIND, content FROM \`$DB\`.debian_binary_files
                WHERE (package, version, architecture, member, path) IN
                      (SELECT package, version, architecture, 'data', path FROM keys)
                FORMAT RowBinary" \
        | elf_sandbox "$lib" "$w/out" "$pin/claims" "$id"
    st=("${PIPESTATUS[@]}")
    set -e
    [ "${st[0]}" = 0 ] || die "elf $id: reading the files failed (exit ${st[0]})"
    [ "${st[1]}" = 0 ] || die "elf $id: the parser failed (exit ${st[1]})"
    inputs="$(elf_summary_field "d['inputs']" "$w/out/summary.json")"
    [ "$inputs" = "$n" ] || die "elf $id: the parser read $inputs files of $n"

    for t in $ELF_TABLES; do
        f="$(elf_out_name "$t")"
        expected="$(elf_summary_field "d['rows']['$f']" "$w/out/summary.json")"
        [ "$expected" != 0 ] || continue
        for attempt in 1 2 3; do
            qid="debian_binary_elf-$id-$f-$(date +%s)-$attempt"
            echo "$t $qid" >> "$pin/inflight/$id"
            if ch --query_id "$qid" --input_format_max_block_size_bytes 67108864 \
                  --query "INSERT INTO \`$DB\`.\`${t}_staging\` FORMAT RowBinary" < "$w/out/$f.rb"; then
                got="$(inserted_rows "$qid")"
                [ "$got" != "$expected" ] || break
                warn "elf $id: $t took $got rows of $expected"
            else
                warn "elf $id: inserting into $t failed (attempt $attempt)"
            fi
            drop_parts_of "${t}_staging" "$qid"
            [ "$attempt" -lt 3 ] || die "elf $id: $t: three failed inserts"
            sleep 60
        done
    done
    mv "$w/out/summary.json" "$pin/done/$id.json"
    rm -f "$pin/inflight/$id"
    rm -rf "$w"
    log "elf $id: $(printf "%'d" "$n") files, $(elf_summary_field "d['rows']['elf']" "$pin/done/$id.json") objects"
}

# Every staging table holds exactly the rows the done markers account for.
elf_check_staged() {
    local pin="$1" t f staged marked
    for t in $ELF_TABLES; do
        f="$(elf_out_name "$t")"
        staged="$(table_rows "${t}_staging")"
        marked=0
        if compgen -G "$pin/done/*.json" >/dev/null; then
            marked="$(elf_summary_field "d['rows']['$f']" "$pin/done"/*.json)"
        fi
        [ "$staged" = "$marked" ] \
            || die "${t}_staging holds $staged rows, the chunk markers account for $marked; refusing to guess"
    done
}

debian_binary_elf_run() {
    local pin="$STATE_DIR/elf" t fp lib chunk total pending rec tt qid
    lib="$(elf_python_lib)"
    command -v bwrap >/dev/null || apt_install bubblewrap
    log "fingerprinting the ELF candidates"
    fp="$(elf_fingerprint)"

    # THE CANDIDATE LIST IS PINNED, with the fingerprint it was made under. A run that dies
    # resumes against the same list - unless debian_binary_files or the parser changed in
    # between, and then the list is the wrong one and the run starts over.
    if [ -s "$pin/fingerprint" ] && [ "$(cat "$pin/fingerprint")" != "$fp" ]; then
        warn "debian_binary_files or the parser changed since the ELF pass started; starting over"
        rm -rf "$pin"
    fi
    if [ -d "$pin/chunks" ]; then
        for t in $ELF_TABLES; do
            table_exists "${t}_staging" || { warn "${t}_staging is gone; starting over"; rm -rf "$pin"; break; }
        done
    fi
    if [ ! -d "$pin/chunks" ]; then
        if [ "$fp" = "$(state_get elf_fingerprint)" ] && [ "${ELF_FORCE:-0}" != 1 ]; then
            log "the ELF tables are up to date ($fp); nothing to do"
            return 0
        fi
        rm -rf "$pin"; mkdir -p "$pin/done" "$pin/inflight" "$pin/claims"
        for t in $ELF_TABLES; do
            create_staging "$t" "${t}_staging" >/dev/null
        done
        # One file per distinct content - the first by key, so the choice is the same every time.
        # Keys only: the content is read later, chunk by chunk, never in an aggregation.
        ch_query "SELECT package, version, architecture, path, size FROM (
                      SELECT package, version, architecture, path, size, sha256
                      FROM \`$DB\`.debian_binary_files WHERE $ELF_CANDIDATES
                      ORDER BY sha256, package, version, architecture, path
                      LIMIT 1 BY sha256)
                  ORDER BY package, version, architecture, path
                  FORMAT TabSeparated" > "$pin/todo.tsv"
        # Smoke tests only. The dataset is every object, not a corner of them.
        if [ -n "${ELF_LIMIT:-}" ]; then
            warn "ELF_LIMIT=$ELF_LIMIT: one file in $ELF_LIMIT, a sample, not the dataset"
            awk -v n="$ELF_LIMIT" 'NR % int(n) == 0' "$pin/todo.tsv" > "$pin/todo.s"
            mv "$pin/todo.s" "$pin/todo.tsv"
        fi
        mkdir -p "$pin/chunks.tmp"
        awk -F'\t' -v cap="$ELF_CHUNK_BYTES" -v dir="$pin/chunks.tmp" '
            BEGIN { c = 1; f = sprintf("%s/c%05d.tsv", dir, c) }
            { if (bytes > 0 && bytes + $5 > cap) { close(f); c++; f = sprintf("%s/c%05d.tsv", dir, c); bytes = 0 }
              bytes += $5; print $1 "\t" $2 "\t" $3 "\t" $4 > f }' "$pin/todo.tsv"
        mv "$pin/chunks.tmp" "$pin/chunks"
        echo "$fp" > "$pin/fingerprint"
    else
        log "resuming the ELF pass pinned at $(date -u -r "$pin/fingerprint" +%FT%TZ)"
    fi
    for t in $ELF_TABLES; do ch_query "SYSTEM STOP MERGES \`$DB\`.\`${t}_staging\`"; done

    # Undo the inserts that were in flight when the last run died, then check that what is
    # staged is exactly what the markers account for.
    for rec in "$pin/inflight"/*; do
        [ -e "$rec" ] || continue
        warn "elf $(basename "$rec"): undoing the inserts of an interrupted chunk"
        while read -r tt qid; do drop_parts_of "${tt}_staging" "$qid"; done < "$rec"
        rm -f "$rec"
    done
    elf_check_staged "$pin"

    total="$(ls "$pin/chunks" | wc -l)"
    pending="$(for chunk in "$pin/chunks"/c*.tsv; do
        [ -e "$pin/done/$(basename "$chunk" .tsv).json" ] || echo x; done | grep -c . || true)"
    log "ELF pass: $pending of $total chunk(s) to read, $ELF_JOBS at a time"
    local running=0 failed=0
    for chunk in "$pin/chunks"/c*.tsv; do
        [ ! -e "$pin/done/$(basename "$chunk" .tsv).json" ] || continue
        debian_binary_elf_chunk "$pin" "$chunk" "$lib" &
        running=$((running + 1))
        if [ "$running" -ge "$ELF_JOBS" ]; then
            wait -n || failed=$((failed + 1))
            running=$((running - 1))
        fi
        [ "$failed" = 0 ] || break
    done
    while [ "$running" -gt 0 ]; do
        wait -n || failed=$((failed + 1))
        running=$((running - 1))
    done
    [ "$failed" = 0 ] || die "ELF pass: $failed chunk(s) failed; the next run resumes"

    elf_check_staged "$pin"
    local todo inputs objects distinct errors dwarf
    todo="$(grep -c . "$pin/todo.tsv")"
    inputs="$(elf_summary_field "d['inputs']" "$pin/done"/*.json)"
    [ "$inputs" = "$todo" ] || die "ELF pass: $inputs files read of $todo listed"
    # DWARF that could not be read is not counted: pyelftools applies the relocations of a .o's
    # debug sections itself and knows them for some machines only - on the 1% sample, 812 of
    # 848 errors were AVR objects' "Unsupported relocation type". Everything else about those
    # objects was read; only dwarf_units is missing them.
    read -r objects distinct errors dwarf < <(ch_query "
        SELECT count(), uniqExact(sha256), countIf(error != '' AND NOT startsWith(error, 'dwarf:')),
               countIf(startsWith(error, 'dwarf:'))
        FROM \`$DB\`.debian_binary_elf_staging" | tr '\t' ' ')
    [ "$objects" = "$distinct" ] || die "ELF pass: $objects objects but $distinct distinct; the claims failed"
    log "ELF pass: $(printf "%'d" "$objects") objects, $(printf "%'d" "$errors") with an error, $(printf "%'d" "$dwarf") more whose DWARF could not be read"
    # A parser that falls over on everything still writes a row per object, so a run of errors
    # is a broken parser, not a strange archive. 36 in 29,598 on the sample.
    [ "$((errors * 1000))" -le "$((objects * ${ELF_MAX_ERROR_PERMILLE:-10}))" ] \
        || die "ELF pass: $errors of $objects objects have errors; refusing to swap"

    for t in $ELF_TABLES; do
        replace_from_staging "$t" "${t}_staging"
    done
    state_set elf_fingerprint "$fp"
    rm -rf "$pin"
    log "ELF tables loaded: $(printf "%'d" "$(table_rows debian_binary_elf)") objects, $(printf "%'d" "$(table_rows debian_binary_elf_symbols)") symbols"
}
