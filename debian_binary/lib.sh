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

# Every .deb in the manifest gets a package row, read or not, so all of them are compared. With
# `entries > 0` a release with a .deb gone from the archive (buzz is 38 short, rex 1, sarge and
# lenny 2) never matched, and every run reloaded it.
debian_binary_live_fingerprint() {
    table_exists "$BL_PACKAGES" || { echo 0; return; }
    ch_query "SELECT ifNull(groupBitXor(cityHash64(package, version, architecture)), 0)
              FROM \`$DB\`.\`$BL_PACKAGES\` WHERE $BL_WHERE"
}

debian_binary_py() { python3 -I "$DATASET_DIR/chunks.py" "$@"; }

# The sid tables: the whole of unstable, replaced as a whole.
debian_binary_run() {
    BL_LABEL="$DEB_SUITE ($DEB_ARCHES + all)"
    BL_FILES=debian_binary_files BL_PACKAGES=debian_binary_packages
    BL_S_FILES=debian_binary_files_staging BL_S_PACKAGES=debian_binary_packages_staging
    BL_PIN="$STATE_DIR/index" BL_INDEXES=debian_binary_indexes BL_WHERE=1 BL_QID=debian_binary
    BL_MIRROR="$DEB_MIRROR" BL_RELEASE="" BL_PACKAGE_PREFIX="" BL_SWAP=replace_from_staging
    debian_binary_load
}

# debian_binary_load: one load, described by the BL_* variables -
#   BL_FILES, BL_PACKAGES       the tables
#   BL_S_FILES, BL_S_PACKAGES   their staging tables
#   BL_PIN                      the directory the index is pinned in
#   BL_INDEXES                  a function: <dir> -> fetches the indexes, prints parse_packages.py's
#                               arguments one per line, writes <dir>/translations.list
#   BL_WHERE                    which rows of BL_PACKAGES this load replaces, for the fingerprint
#   BL_RELEASE                  the value of the `release` column, or empty for tables without one
#   BL_PACKAGE_PREFIX           SQL for the package table's columns in front of `package`
#   BL_MIRROR, BL_QID, BL_LABEL where from, the query id prefix, what to call it in the log
#   BL_SWAP                     a function: <table> <staging> -> puts the staged rows live
debian_binary_load() {
    local s_files s_packages pin="$BL_PIN" rows man chunk id done_rows staged
    local n i total pending orphans expected before after

    # THE INDEX IS PINNED FOR AS LONG AS THE STAGING TABLE EXISTS. sid's indexes are regenerated
    # four times a day, and the chunks a resumed run skips are only the same chunks if they are
    # cut from the same index. A load that started fresh fetches a fresh index; one that resumes
    # keeps the index it started with, and the next scheduled run catches up.
    s_files="$BL_S_FILES"
    if ! table_exists "$s_files"; then
        rm -rf "$pin"
    fi
    if [ ! -s "$pin/manifest.jsonl" ]; then
        rm -rf "$pin"; mkdir -p "$pin/done"
        log "fetching the binary indexes for $BL_LABEL"
        # Through a file, not a process substitution, so that a failed fetch stops the run
        # instead of handing the parser half a list.
        "$BL_INDEXES" "$pin/dists" > "$pin/parse.args"
        mapfile -t specs < "$pin/parse.args"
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
    table_exists "$s_files" || create_staging "$BL_FILES" "$s_files" >/dev/null
    # PACKED PARTS, so the swap does not need a compaction. Merges are off on staging until the
    # swap, and each chunk's insert leaves dozens of parts: buster had 885 at the end, and as
    # ordinary wide parts (~40 objects each on R2) moving them was too slow, so compact_staging
    # ran an OPTIMIZE FINAL over 90 GiB that took six hours with the writer's merge pool full.
    # A packed part is one object, so 900 of them move in minutes. New parts only: a staging
    # table carried over from before this change keeps its parts as they are, and is compacted.
    ch_query "ALTER TABLE \`$DB\`.\`$s_files\` MODIFY SETTING min_bytes_for_full_part_storage = 1073741824"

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
        DEB_JOBS="$DEB_JOBS" DEB_MIRROR="$BL_MIRROR" DEB_ROW_PREFIX="$BL_RELEASE" \
            python3 -I "$DATASET_DIR/fetch.py" --manifest "$chunk" \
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
            qid="$BL_QID-${id%.jsonl}-$(date +%s)-$attempt"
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
                     --query "INSERT INTO \`$DB\`.\`$s_files\` (${BL_RELEASE:+release, }$DEB_FILE_COLUMNS) FORMAT RowBinary"; then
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
    s_packages="$(create_staging "$BL_PACKAGES" "$BL_S_PACKAGES")"
    debian_binary_py merge "$rows" "$pin/done"/* > "$WORK_DIR/packages.jsonl"
    ch --query "INSERT INTO \`$DB\`.\`$s_packages\`
        SELECT $BL_PACKAGE_PREFIX * REPLACE (unhex(deb_sha256) AS deb_sha256)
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

    n="$(grep -c . "$rows")"
    # Compact only if the staging table holds ordinary (unpacked) small parts in numbers; packed
    # ones are cheaper to move than to merge.
    local unpacked
    unpacked="$(ch_query "SELECT count() FROM system.parts WHERE database = '$DB' AND table = '$s_files'
                          AND active AND part_storage_type = 'Full' AND bytes_on_disk < 1073741824")"
    if [ "${unpacked:-999}" -le 32 ]; then
        COMPACT_STAGING_MAX_PARTS=100000 "$BL_SWAP" "$BL_FILES" "$s_files"
    else
        "$BL_SWAP" "$BL_FILES" "$s_files"
    fi
    "$BL_SWAP" "$BL_PACKAGES" "$s_packages"
    rm -rf "$pin"
    log "$BL_LABEL: loaded $(printf "%'d" "$in_files") entries from $(printf "%'d" "$n") binary packages"
}

################################################################################
# Every stable release: debian_binary_release_files and debian_binary_release_packages
################################################################################
#
# The same two tables for each of the eighteen stable releases from 1.1 buzz (1996) to 13 trixie
# (2025), with `release` in front of the key and as the partition, so that the evolution of a
# package, a file or a binary can be followed across thirty years. Each release is its final
# state: the last point release of an archived one, the current point release of bookworm and
# trixie. Not the security archive, not -updates, not backports.
#
# ONE ARCHITECTURE PER RELEASE, THE PC ONE. i386 until sarge, amd64 from etch, which is the
# first release with amd64 in it. arch:all comes along as it does for sid.
#
# THE ARCHIVED RELEASES ARE ON archive.debian.org, one host, not a CDN - Debian asks for it to be
# used gently, so DEB_RELEASE_JOBS streams (4) rather than sid's six. Whether a release is still
# on deb.debian.org is asked, not assumed: bookworm moves to the archive some time after its
# end of life, and the loader follows it there without a change.
#
# An archived release does not change, so after its first load the fingerprint matches and it
# costs one index download a week. bookworm and trixie change with each point release, and are
# reloaded - just their partitions - when they do.

DEB_ARCHIVE="${DEB_ARCHIVE:-https://archive.debian.org/debian}"
DEB_RELEASE_JOBS="${DEB_RELEASE_JOBS:-4}"
# codename, version, release date (of x.0, from the release announcements), architecture.
DEB_RELEASES="buzz 1.1 1996-06-17 i386
rex 1.2 1996-12-12 i386
bo 1.3 1997-06-05 i386
hamm 2.0 1998-07-24 i386
slink 2.1 1999-03-09 i386
potato 2.2 2000-08-15 i386
woody 3.0 2002-07-19 i386
sarge 3.1 2005-06-06 i386
etch 4.0 2007-04-08 amd64
lenny 5.0 2009-02-14 amd64
squeeze 6.0 2011-02-06 amd64
wheezy 7 2013-05-04 amd64
jessie 8 2015-04-25 amd64
stretch 9 2017-06-17 amd64
buster 10 2019-07-06 amd64
bullseye 11 2021-08-14 amd64
bookworm 12 2023-06-10 amd64
trixie 13 2025-08-09 amd64"

# debian_binary_fetch_index <url without extension> <out>: the first of .xz, .gz, .bz2 and no
# extension that exists, decompressed to <out>. Returns 1 if none exists; any other failure
# stops the run. The old releases have .gz only, the new ones .xz, and an index that is
# missing for a component (buzz has no contrib) is not an error, but a failed download is.
debian_binary_fetch_index() {
    local url="$1" out="$2" ext code
    for ext in .xz .gz .bz2 ""; do
        code="$(curl -sSL --max-time 300 -A "$DEB_UA" -o "$out.dl" -w '%{http_code}' "$url$ext")" \
            || die "could not fetch $url$ext"
        case "$code" in
            200) case "$ext" in
                     .xz) xz -dc "$out.dl" > "$out" ;;
                     .gz) gzip -dc "$out.dl" > "$out" ;;
                     .bz2) bzip2 -dc "$out.dl" > "$out" ;;
                     *) mv "$out.dl" "$out" ;;
                 esac || die "could not decompress $url$ext"
                 rm -f "$out.dl"
                 return 0 ;;
            404|403) ;;
            *) die "$url$ext: HTTP $code" ;;
        esac
    done
    rm -f "$out.dl"
    return 1
}

# The indexes of the release in BL_RELEASE, as BL_INDEXES wants them.
debian_binary_release_indexes() {
    local dir="$1" comps c a out found=0
    mkdir -p "$dir"
    : > "$dir/translations.list"
    comps=""
    if debian_binary_fetch_index "$BL_MIRROR/dists/$BL_RELEASE/Release" "$dir/Release"; then
        comps="$(sed -n 's/^Components: *//p' "$dir/Release" | tr ' ' '\n' | grep -v / | tr '\n' ' ')"
    fi
    # buzz and rex have no Release file.
    [ -n "$comps" ] || comps="main contrib non-free"
    for c in $comps; do
        for a in "$BL_ARCH" all; do
            out="$dir/Packages.$c.$a"
            if debian_binary_fetch_index "$BL_MIRROR/dists/$BL_RELEASE/$c/binary-$a/Packages" "$out"; then
                echo "$c:$out"
                found=$((found + 1))
            fi
        done
        # Long descriptions moved out of Packages into Translation-en with squeeze (2011);
        # before that they are in the index itself.
        if debian_binary_fetch_index "$BL_MIRROR/dists/$BL_RELEASE/$c/i18n/Translation-en" "$dir/Translation-en.$c"; then
            echo "$dir/Translation-en.$c" >> "$dir/translations.list"
        fi
    done
    [ "$found" -gt 0 ] || die "$BL_RELEASE: no Packages index for $BL_ARCH under $BL_MIRROR"
    # 1996's paths, see parse_packages.py.
    case "$BL_RELEASE" in
        buzz) echo "--rewrite=Debian-1.1/=dists/buzz/main/" ;;
        rex) printf '%s\n' "--rewrite=Debian-1.2/=dists/rex/main/" \
                           "--rewrite=contrib/=dists/rex/contrib/" \
                           "--rewrite=non-free/=dists/rex/non-free/" ;;
    esac
}

# debian_binary_releases_run [<codename>...]: every release, oldest first, or the ones named.
debian_binary_releases_run() {
    local rel ver date arch want="$*" done=0 line lines
    # An array, not `while read ... <<<`: something in the load that reads stdin would eat the
    # rest of the list.
    mapfile -t lines <<<"$DEB_RELEASES"
    for line in "${lines[@]}"; do
        read -r rel ver date arch <<<"$line"
        if [ -n "$want" ] && ! grep -qw "$rel" <<<"$want"; then continue; fi
        BL_RELEASE="$rel" BL_ARCH="$arch" BL_LABEL="$ver $rel ($arch + all)"
        if curl -fs -o /dev/null --max-time 120 -A "$DEB_UA" "$DEB_MIRROR/dists/$rel/Release"; then
            BL_MIRROR="$DEB_MIRROR"
        else
            BL_MIRROR="$DEB_ARCHIVE"
        fi
        BL_FILES=debian_binary_release_files BL_PACKAGES=debian_binary_release_packages
        BL_S_FILES="debian_binary_release_files_staging_$rel"
        BL_S_PACKAGES="debian_binary_release_packages_staging_$rel"
        BL_PIN="$STATE_DIR/release-$rel" BL_INDEXES=debian_binary_release_indexes
        BL_WHERE="release = '$rel'" BL_QID="debian_binary-$rel" BL_SWAP=replace_partitions_from_staging
        BL_PACKAGE_PREFIX="'$rel' AS release, '$ver' AS release_version, toDate('$date') AS release_date,"
        DEB_JOBS="$DEB_RELEASE_JOBS" debian_binary_load
        done=$((done + 1))
    done
    [ "$done" -gt 0 ] || die "no release matches '$want'"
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

# Where candidates come from: sid and every stable release. `release` is '' for sid. The objects
# are content-addressed, so a library unchanged from bullseye to trixie is one object, and the
# ELF tables describe whichever files have its sha256, in whichever table.
ELF_SOURCES="SELECT '' AS release, package, version, architecture, path, size, sha256
             FROM \`$DB\`.debian_binary_files WHERE $ELF_CANDIDATES
             UNION ALL
             SELECT release, package, version, architecture, path, size, sha256
             FROM \`$DB\`.debian_binary_release_files WHERE $ELF_CANDIDATES"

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
    local lib="$1" out="$2" claims="$3" id="$4" known="$5"
    prlimit --as="$ELF_MEMORY_BYTES" --core=0 -- \
    bwrap --unshare-all --unshare-user --disable-userns --die-with-parent --new-session \
          --cap-drop ALL \
          --ro-bind /usr /usr --symlink usr/lib /lib --symlink usr/lib64 /lib64 \
          --symlink usr/bin /bin \
          --ro-bind "$DATASET_DIR/elf_meta.py" /app/elf_meta.py --ro-bind "$lib" /app/lib \
          --bind "$out" /out --bind "$claims" /claims --ro-bind "$known" /known \
          --proc /proc --dev /dev --tmpfs /tmp --clearenv --setenv PATH /usr/bin \
          ${ELF_OBJECT_SECONDS:+--setenv ELF_OBJECT_SECONDS "$ELF_OBJECT_SECONDS"} \
          ${ELF_DWARF:+--setenv ELF_DWARF "$ELF_DWARF"} \
          -- python3 -I /app/elf_meta.py --lib /app/lib --out /out --claims /claims --known /known \
                --chunk "$id"
}

# What the tables were built from, and by what: the parser's own hash with the set of distinct
# candidate contents. The same fingerprint means a rebuild would produce the same rows.
elf_code() { { cat "$DATASET_DIR/elf_meta.py"; echo "$PYELFTOOLS"; } | sha256sum | cut -c1-16; }

elf_fingerprint() {
    local input
    input="$(ch_query "SELECT groupBitXor(cityHash64(sha256)), count()
                       FROM (SELECT DISTINCT sha256 FROM ($ELF_SOURCES))" | tr '\t' '-')"
    echo "$(elf_code)-$input"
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
    # One row per key: an archive can hold a path twice - potato's maelstrom and xcontrib list
    # every entry of their data.tar twice, so the table (faithfully) does too, and the parser's
    # count of inputs then ran 18 over the keys and failed the chunk.
    set +e
    ch --external --file="$chunk" --name=keys \
       --structure='release String, package String, version String, architecture String, path String' \
       --query "SELECT sha256, size, $ELF_KIND, content FROM \`$DB\`.debian_binary_files
                WHERE (package, version, architecture, member, path) IN
                      (SELECT package, version, architecture, 'data', path FROM keys WHERE release = '')
                LIMIT 1 BY package, version, architecture, path
                UNION ALL
                SELECT sha256, size, $ELF_KIND, content FROM \`$DB\`.debian_binary_release_files
                WHERE (release, package, version, architecture, member, path) IN
                      (SELECT release, package, version, architecture, 'data', path FROM keys WHERE release != '')
                LIMIT 1 BY release, package, version, architecture, path
                FORMAT RowBinary" \
        | elf_sandbox "$lib" "$w/out" "$pin/claims" "$id" "$pin/known.bin"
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

# INCREMENTAL UNLESS THE PARSER CHANGED. An object's rows are a function of its bytes and of the
# parser, so an object already in debian_binary_elf is never read again: a run parses only the
# sha256s it has not seen and appends them. That is what makes the stable releases affordable -
# their objects are read once, not every week with sid. The price is that an object which left
# sid stays in the tables; a full rebuild (a new elf_meta.py or pyelftools, or ELF_FORCE=1)
# starts from nothing and keeps only what some file still has.
debian_binary_elf_run() {
    local pin="$STATE_DIR/elf" t fp lib chunk total pending rec tt qid mode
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
        mode=full
        if [ "${ELF_FORCE:-0}" != 1 ] && [ "$(state_get elf_fingerprint | cut -d- -f1)" = "$(elf_code)" ] \
                && [ "$(table_rows debian_binary_elf)" -gt 0 ]; then
            mode=incremental
        fi
        echo "$mode" > "$pin/mode"
        # What is already there, for the parser to skip - archive members above all, which the
        # NOT IN below cannot see. FixedString in RowBinary is the raw bytes, and ORDER BY on it
        # is the byte order the parser's binary search assumes.
        : > "$pin/known.bin"
        if [ "$mode" = incremental ]; then
            ch --query "SELECT DISTINCT sha256 FROM \`$DB\`.debian_binary_elf ORDER BY sha256
                        FORMAT RowBinary" > "$pin/known.bin"
        fi
        for t in $ELF_TABLES; do
            create_staging "$t" "${t}_staging" >/dev/null
        done
        # One file per distinct content - sid's first, then by key, so the choice is the same
        # every time. Keys only: the content is read later, chunk by chunk, never in an
        # aggregation.
        ch_query "SELECT release, package, version, architecture, path, size FROM (
                      SELECT * FROM ($ELF_SOURCES)
                      $([ "$mode" = full ] || echo "WHERE sha256 NOT IN (SELECT sha256 FROM \`$DB\`.debian_binary_elf)")
                      ORDER BY sha256, release, package, version, architecture, path
                      LIMIT 1 BY sha256)
                  ORDER BY release, package, version, architecture, path
                  FORMAT TabSeparated" > "$pin/todo.tsv"
        log "ELF pass ($mode): $(printf "%'d" "$(grep -c . "$pin/todo.tsv" || true)") object(s) to read"
        # Smoke tests only. The dataset is every object, not a corner of them.
        if [ -n "${ELF_LIMIT:-}" ]; then
            warn "ELF_LIMIT=$ELF_LIMIT: one file in $ELF_LIMIT, a sample, not the dataset"
            awk -v n="$ELF_LIMIT" 'NR % int(n) == 0' "$pin/todo.tsv" > "$pin/todo.s"
            mv "$pin/todo.s" "$pin/todo.tsv"
        fi
        mkdir -p "$pin/chunks.tmp"
        awk -F'\t' -v cap="$ELF_CHUNK_BYTES" -v dir="$pin/chunks.tmp" '
            BEGIN { c = 1; f = sprintf("%s/c%05d.tsv", dir, c) }
            { if (bytes > 0 && bytes + $6 > cap) { close(f); c++; f = sprintf("%s/c%05d.tsv", dir, c); bytes = 0 }
              bytes += $6; print $1 "\t" $2 "\t" $3 "\t" $4 "\t" $5 > f }' "$pin/todo.tsv"
        mv "$pin/chunks.tmp" "$pin/chunks"
        echo "$fp" > "$pin/fingerprint"
    else
        log "resuming the ELF pass pinned at $(date -u -r "$pin/fingerprint" +%FT%TZ)"
    fi
    mode="$(cat "$pin/mode" 2>/dev/null || echo full)"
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
    # An incremental run with nothing new has no chunks at all.
    pending="$(for chunk in "$pin/chunks"/c*.tsv; do
        [ -e "$chunk" ] || continue
        [ -e "$pin/done/$(basename "$chunk" .tsv).json" ] || echo x; done | grep -c . || true)"
    log "ELF pass: $pending of $total chunk(s) to read, $ELF_JOBS at a time"
    local running=0 failed=0
    for chunk in "$pin/chunks"/c*.tsv; do
        [ -e "$chunk" ] || continue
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
    inputs=0
    if compgen -G "$pin/done/*.json" >/dev/null; then
        inputs="$(elf_summary_field "d['inputs']" "$pin/done"/*.json)"
    fi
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
    if [ "$mode" = incremental ]; then
        local again
        again="$(ch_query "SELECT count() FROM \`$DB\`.debian_binary_elf_staging
                           WHERE sha256 IN (SELECT sha256 FROM \`$DB\`.debian_binary_elf)")"
        [ "$again" = 0 ] || die "ELF pass: $again staged object(s) are already in debian_binary_elf; refusing to append"
    fi
    log "ELF pass: $(printf "%'d" "$objects") objects, $(printf "%'d" "$errors") with an error, $(printf "%'d" "$dwarf") more whose DWARF could not be read"
    # A parser that falls over on everything still writes a row per object, so a run of errors
    # is a broken parser, not a strange archive. 36 in 29,598 on the sample.
    [ "$((errors * 1000))" -le "$((objects * ${ELF_MAX_ERROR_PERMILLE:-10}))" ] \
        || die "ELF pass: $errors of $objects objects have errors; refusing to swap"

    for t in $ELF_TABLES; do
        if [ "$mode" = full ]; then
            replace_from_staging "$t" "${t}_staging"
        elif [ "$(table_rows "${t}_staging")" -gt 0 ]; then
            append_from_staging "$t" "${t}_staging"
        else
            ch_query "DROP TABLE \`$DB\`.\`${t}_staging\`"
        fi
    done
    state_set elf_fingerprint "$fp"
    rm -rf "$pin"
    log "ELF tables loaded: $(printf "%'d" "$(table_rows debian_binary_elf)") objects, $(printf "%'d" "$(table_rows debian_binary_elf_symbols)") symbols"
}
