# Debian: every line of the source of Debian unstable.
#
# 43,892 source packages, 135.5 GB of tarballs, of which 128.6 GB is upstream source as its
# authors shipped it and 1.9 GB is Debian's own packaging. The archive really does carry the
# complete source - that is what makes `apt-get source` work against a plain mirror - so unlike
# Gentoo or Arch, whose repositories hold only build recipes, Debian can be read as a corpus.
#
# Unstable, because it is the only suite that has everything: stable is a frozen subset and
# testing is sid minus whatever is currently broken.
#
# DEB_MIRROR is deb.debian.org, which is a CDN in front of the mirror network and serves the
# world's apt. DEB_JOBS=6 against that is a rounding error; the same six against one of the
# volunteer mirrors listed at debian.org/mirror would not be. Do not point this at one.

DEB_MIRROR="${DEB_MIRROR:-https://deb.debian.org/debian}"
DEB_SUITE="${DEB_SUITE:-sid}"
DEB_COMPONENTS="${DEB_COMPONENTS:-main contrib non-free non-free-firmware}"
DEB_UA="${DEB_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
export DEB_MIRROR DEB_UA
DEB_JOBS="${DEB_JOBS:-6}"
# Source packages per insert. Smaller than CRAN's thousand because a Debian source package is
# two orders of magnitude bigger: a hundred and fifty of them is a few million lines and a
# couple of gigabytes of JSON on the way through.
DEB_CHUNK="${DEB_CHUNK:-150}"

DEB_TABLES=(debian_packages debian_files debian_lines)

# debian_indexes <dir> -> prints "<component>:<path>" for each Sources file it fetched
debian_indexes() {
    local dir="$1" c url out specs=()
    mkdir -p "$dir"
    for c in $DEB_COMPONENTS; do
        url="$DEB_MIRROR/dists/$DEB_SUITE/$c/source/Sources.xz"
        out="$dir/Sources.$c"
        curl -fsS --max-time 300 -A "$DEB_UA" "$url" -o "$out.xz" || die "could not fetch $url"
        xz -dcf "$out.xz" > "$out" || die "could not decompress $out.xz"
        specs+=("$c:$out")
    done
    printf '%s\n' "${specs[@]}"
}

# The same one-number-against-one-number check CRAN uses: an order-independent XOR of a hash per
# (package, version), so "is there anything new in the archive?" needs no ledger. Only packages
# whose sources were actually read count on the live side, or a load that wrote the index and
# then died would fingerprint as complete and nothing would run again.
debian_fingerprint() {
    python3 -c "
import json, sys
for line in open(sys.argv[1], encoding='utf-8'):
    d = json.loads(line)
    print(d['package'] + '\t' + d['version'])
" "$1" | chl --query "SELECT groupBitXor(cityHash64(c1, c2)) FROM table" \
             --input-format TabSeparated --structure 'c1 String, c2 String' --output-format TSVRaw
}

debian_live_fingerprint() {
    table_exists debian_packages || { echo 0; return; }
    ch_query "SELECT ifNull(groupBitXor(cityHash64(package, version)), 0)
              FROM \`$DB\`.debian_packages WHERE lines > 0"
}

debian_run() {
    local work="$WORK_DIR" rows="$WORK_DIR/packages.jsonl" man="$WORK_DIR/manifest.jsonl"
    local todo="$WORK_DIR/todo.jsonl" have="$WORK_DIR/have.txt"
    local s_lines s_files s_packages chunk n i total

    mkdir -p "$work"
    log "fetching the source indexes for $DEB_SUITE"
    mapfile -t specs < <(debian_indexes "$work/dists")
    python3 "$DATASET_DIR/parse_sources.py" --rows "$rows" --manifest "$man" "${specs[@]}" >&2
    total="$(grep -c . "$man")"

    # Smoke tests only. The dataset is Debian, not a corner of it.
    if [ -n "${DEB_LIMIT:-}" ]; then
        warn "DEB_LIMIT=$DEB_LIMIT: loading a sample, not the dataset"
        head -n "$DEB_LIMIT" "$man" > "$man.tmp" && mv "$man.tmp" "$man"
        head -n "$DEB_LIMIT" "$rows" > "$rows.tmp" && mv "$rows.tmp" "$rows"
        total="$DEB_LIMIT"
    fi

    if [ "$(debian_fingerprint "$man")" = "$(debian_live_fingerprint)" ] && [ "${DEB_FORCE:-0}" != 1 ]; then
        log "the archive is unchanged since the last load; nothing to do"
        return 0
    fi

    # The keys the current index asks for, so a half-built staging table from an interrupted
    # run can be checked against them and kept rather than thrown away. 135 GB is too much to
    # re-fetch because chunk nine hit a filename that was not UTF-8.
    python3 -c "
import json, sys
for line in open(sys.argv[1], encoding='utf-8'):
    d = json.loads(line)
    print(d['package'] + '\t' + d['version'])
" "$man" > "$WORK_DIR/keys.tsv"
    s_lines="$(resume_staging debian_lines "$WORK_DIR/keys.tsv")"
    s_files="$(resume_staging debian_files "$WORK_DIR/keys.tsv")"
    s_packages="$(create_staging debian_packages)"

    stage_have "$s_lines" "$s_files" "$have"
    # By version, not by name alone as stage_have does it: 1,319 of sid's 42,882 source packages are
    # in the index in two or more versions, and with one of them staged the others were never
    # fetched. On 2027-01-01 a resumed load came out 1,104 archives short that way.
    local half="SELECT package, version FROM (SELECT DISTINCT package, version FROM \`$DB\`.\`$s_lines\`) AS l
                LEFT ANTI JOIN (SELECT DISTINCT package, version FROM \`$DB\`.\`$s_files\`) AS f USING (package, version)"
    n="$(ch_query "SELECT count() FROM ($half)")" || die "$s_lines: could not look for half-staged versions"
    if [ "$n" != 0 ]; then
        warn "$s_lines: $n package version(s) staged without their file rows; clearing them"
        ch_query "ALTER TABLE \`$DB\`.\`$s_lines\` MODIFY SETTING number_of_free_entries_in_pool_to_execute_mutation = 2" || true
        ch_query "DELETE FROM \`$DB\`.\`$s_lines\` WHERE (package, version) IN ($half) SETTINGS mutations_sync = 2" \
            || die "$s_lines: could not clear the half-staged versions"
    fi
    ch_query "SELECT DISTINCT package, version FROM \`$DB\`.\`$s_files\`" > "$have" || die "$s_files: could not list what is staged"
    if [ -s "$have" ]; then
        log "resuming: $(grep -c . "$have") package version(s) already staged"
        python3 -c "
import json, sys
have = set(l.rstrip('\n') for l in open(sys.argv[1], encoding='utf-8') if l.strip())
out = open(sys.argv[3], 'w', encoding='utf-8')
for line in open(sys.argv[2], encoding='utf-8'):
    d = json.loads(line)
    if d['package'] + '\t' + d['version'] not in have:
        out.write(line)
" "$have" "$man" "$todo"
    else
        cp "$man" "$todo"
    fi

    n="$(grep -c . "$todo" || true)"
    log "$n of $total source package(s) to fetch, $DEB_JOBS at a time"
    rm -rf "$work/chunks"; mkdir -p "$work/chunks"
    split -l "$DEB_CHUNK" -d -a 4 "$todo" "$work/chunks/c" 2>/dev/null || true
    i=0
    for chunk in "$work/chunks"/c*; do
        [ -s "$chunk" ] || continue
        i=$((i + 1))
        DEB_JOBS="$DEB_JOBS" python3 "$DATASET_DIR/fetch.py" --manifest "$chunk" \
            --lines "$work/lines.jsonl" --files "$work/files.jsonl" --jobs "$DEB_JOBS" \
            || die "chunk $i failed"
        ch_insert_file "$s_lines" "$work/lines.jsonl" JSONEachRow
        ch_insert_file "$s_files" "$work/files.jsonl" JSONEachRow
        rm -f "$work/lines.jsonl" "$work/files.jsonl"
        log "chunk $i: $(printf "%'d" "$(ch_query "SELECT count() FROM \`$DB\`.\`$s_lines\`")") lines staged"
    done

    # THE CHECK THAT WOULD HAVE CAUGHT THE TRUNCATION.
    #
    # Nothing inside the data can tell a truncated load from a complete one: debian_files and
    # debian_lines are both written by the same pass, so when a connection reset left
    # robotraconteur with 923 of its 1,783 upstream files, the two tables agreed with each other
    # perfectly and every internal check passed. The only independent witness is the index, which
    # says what each source package is made of.
    #
    # So: every archive the index listed should have produced at least one row. Some legitimately
    # produce none - binutils-avr's .orig.tar.gz is a 540-byte empty stub, and there were 126
    # such archives in the 2026-11 snapshot - which is why this is a threshold rather than zero.
    # A load that lost real content loses far more than that.
    python3 -c "
import json, sys
for line in open(sys.argv[1], encoding='utf-8'):
    d = json.loads(line)
    for a in d['archives']:
        print('%s\t%s\t%s' % (d['package'], d['version'], a['archive']))
" "$man" > "$WORK_DIR/archives.tsv"
    ch_query "DROP TABLE IF EXISTS \`$DB\`.debian_archives_expected"
    ch_query "CREATE TABLE \`$DB\`.debian_archives_expected
              (package String, version String, archive String)
              ENGINE = MergeTree ORDER BY (package, version) SETTINGS disk = '$(dataset_disk)'"
    ch_insert_file debian_archives_expected "$WORK_DIR/archives.tsv" TabSeparated
    local empty
    empty="$(ch_query "
        SELECT count() FROM \`$DB\`.debian_archives_expected AS e
        LEFT ANTI JOIN (SELECT DISTINCT package, version, archive FROM \`$DB\`.\`$s_files\`) AS f
        USING (package, version, archive)")"
    ch_query "DROP TABLE IF EXISTS \`$DB\`.debian_archives_expected"
    log "$empty of $(grep -c . "$WORK_DIR/archives.tsv") archives produced no rows"
    [ "${empty:-999999}" -le "${DEB_MAX_EMPTY_ARCHIVES:-300}" ] \
        || die "$empty archives produced nothing; the load is short, refusing to swap"

    log "building the package table from what was read"
    ch --date_time_input_format best_effort --query "INSERT INTO \`$DB\`.\`$s_packages\`
        SELECT p.package, p.version, p.component, p.format, p.section, p.priority, p.maintainer,
               p.uploaders, p.homepage, p.vcs_browser, p.vcs_git, p.standards_version,
               p.architecture, p.binary, p.build_depends, p.build_depends_indep, p.testsuite,
               p.directory, p.archive_bytes,
               ifNull(f.files, 0), ifNull(f.text_files, 0), ifNull(f.lines, 0), ifNull(f.bytes, 0)
        FROM input('package LowCardinality(String), version String, component LowCardinality(String),
                    format LowCardinality(String), section LowCardinality(String),
                    priority LowCardinality(String), maintainer String, uploaders Array(String),
                    homepage String, vcs_browser String, vcs_git String,
                    standards_version LowCardinality(String),
                    architecture Array(LowCardinality(String)), binary Array(String),
                    build_depends Array(String), build_depends_indep Array(String),
                    testsuite Array(LowCardinality(String)), directory String,
                    archive_bytes UInt64, files UInt32, text_files UInt32,
                    lines UInt64, bytes UInt64') AS p
        LEFT JOIN (
            SELECT package, version, count() AS files, countIf(skipped = '') AS text_files,
                   sum(lines) AS lines, sum(size) AS bytes
            FROM \`$DB\`.\`$s_files\` GROUP BY package, version
        ) AS f ON f.package = p.package AND f.version = p.version
        FORMAT JSONEachRow" < "$rows"

    replace_from_staging debian_lines "$s_lines"
    replace_from_staging debian_files "$s_files"
    replace_from_staging debian_packages "$s_packages"
    log "loaded $(printf "%'d" "$(table_rows debian_lines)") lines from $(table_rows debian_packages) source packages"
}

################################################################################
# Every stable release: debian_release_packages, debian_release_files, debian_release_lines
################################################################################
#
# The same three tables for each of the eighteen stable releases, 1.1 buzz (1996) to 13 trixie
# (2025), with `release` in front of the key and as the partition: the source of each release as
# it was left - its last point release, or the current one of bookworm and trixie - so code can
# be followed across thirty years. Not the security archive, -updates or backports. About 640 GB
# of tarballs, against sid's 135.
#
# BEFORE HAMM THERE IS NO SOURCES INDEX. buzz, rex and bo keep their source packages as files
# under source/<section>/, so their index is rebuilt from the directory listings and the .dsc
# files found there; see listing_sources.py.
#
# The archived releases are on archive.debian.org, one host rather than a CDN: four streams.
# Whether a release is still on deb.debian.org is asked, not assumed.
#
# EACH CHUNK IS ITS OWN TABLE UNTIL IT IS VERIFIED. The sid loader resumes by asking the staging
# table which packages it holds and clears half-written ones with a mutation; that works on one
# table of 44 thousand packages and is the part that keeps failing. Here a chunk is inserted into
# a small table of its own, counted, and moved into the release's staging table in one MOVE
# PARTITION - atomic, and on packed parts a copy of one object. A run that dies mid-insert loses
# only the chunk table; one that dies between the two moves (lines, then files) is told apart by
# the row counts against the markers, and finishes the chunk without loading it twice. Merges run
# on the staging tables as usual; nothing ever needs to be dropped by part.

DEB_ARCHIVE="${DEB_ARCHIVE:-https://archive.debian.org/debian}"
DEB_RELEASE_JOBS="${DEB_RELEASE_JOBS:-4}"
# Chunks fetched and inserted at the same time. Three heavy inserts is about what the writer's
# shared memory takes alongside everything else.
DEB_RELEASE_CHUNKS="${DEB_RELEASE_CHUNKS:-3}"
# Tarball bytes per chunk. A gigabyte of source is some fifty million lines and a few gigabytes of
# JSON on local disk on the way through.
DEB_RELEASE_CHUNK_BYTES="${DEB_RELEASE_CHUNK_BYTES:-400000000}"
# codename, version, release date (of x.0, from the release announcements)
DEB_RELEASES="buzz 1.1 1996-06-17
rex 1.2 1996-12-12
bo 1.3 1997-06-05
hamm 2.0 1998-07-24
slink 2.1 1999-03-09
potato 2.2 2000-08-15
woody 3.0 2002-07-19
sarge 3.1 2005-06-06
etch 4.0 2007-04-08
lenny 5.0 2009-02-14
squeeze 6.0 2011-02-06
wheezy 7 2013-05-04
jessie 8 2015-04-25
stretch 9 2017-06-17
buster 10 2019-07-06
bullseye 11 2021-08-14
bookworm 12 2023-06-10
trixie 13 2025-08-09"

# debian_fetch_index <url without extension> <out>: the first of .xz, .gz, .bz2 and no extension
# that exists, decompressed. Returns 1 if none does; any other failure stops the run.
debian_fetch_index() {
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

# debian_release_indexes <dir> <release> <mirror> -> "<component>:<Sources file>" per line
debian_release_indexes() {
    local dir="$1" rel="$2" mirror="$3" comps="" c found=0
    mkdir -p "$dir"
    if debian_fetch_index "$mirror/dists/$rel/Release" "$dir/Release"; then
        comps="$(sed -n 's/^Components: *//p' "$dir/Release" | tr ' ' '\n' | grep -v / | tr '\n' ' ')"
    fi
    [ -n "$comps" ] || comps="main contrib non-free"
    for c in $comps; do
        if debian_fetch_index "$mirror/dists/$rel/$c/source/Sources" "$dir/Sources.$c"; then
            echo "$c:$dir/Sources.$c"
            found=$((found + 1))
        fi
    done
    [ "$found" = 0 ] || return 0
    # No index: buzz, rex, bo. buzz's binary index names the packages its tarballs belong to.
    log "$rel has no Sources index; rebuilding one from the directory listings and .dsc files"
    local hints=()
    if debian_fetch_index "$mirror/dists/$rel/main/binary-i386/Packages" "$dir/Packages.hints"; then
        hints=(--hints "$dir/Packages.hints")
    fi
    python3 -I "$DATASET_DIR/listing_sources.py" --base "$mirror" --release "$rel" --out "$dir" \
        "${hints[@]}" > "$dir/components" || die "$rel: could not rebuild the Sources index"
    while read -r c; do
        [ -n "$c" ] && echo "$c:$dir/Sources.$c"
    done < "$dir/components"
}

debian_release_marker_sum() {   # <field 2|3> -> the sum over the done markers
    local f="$1" pin="$2"
    if compgen -G "$pin/done/*" >/dev/null; then
        cat "$pin/done"/* | awk -v f="$f" '{ s += $f } END { print s + 0 }'
    else
        echo 0
    fi
}

# Moves every partition of a chunk table into the staging table (there is one: the release).
debian_release_move() {
    local from="$1" to="$2" p
    for p in $(ch_query "SELECT DISTINCT partition_id FROM system.parts
                         WHERE database = '$DB' AND table = '$from' AND active"); do
        ch_query "ALTER TABLE \`$DB\`.\`$from\` MOVE PARTITION ID '$p' TO TABLE \`$DB\`.\`$to\`"
    done
}

# debian_release_chunk <release> <mirror> <pin> <chunk file> <lines staging> <files staging>
# One chunk: fetch, insert into the chunk's own tables, count, then - under the release's lock -
# move into staging and write the marker.
debian_release_chunk() {
    local rel="$1" mirror="$2" pin="$3" chunk="$4" sl="$5" sf="$6"
    local id L F skip="" old=0 attempt
    id="$(basename "$chunk" .jsonl)"
    local w="$WORK_DIR/release-$rel-$id"
    local cl="debian_release_lines_chunk_${rel}_$id" cf="debian_release_files_chunk_${rel}_$id"
    if [ -s "$pin/partial/$id" ]; then read -r skip old < "$pin/partial/$id"; fi
    rm -rf "$w"; mkdir -p "$w"
    DEB_JOBS="$DEB_RELEASE_JOBS" DEB_MIRROR="$mirror" DEB_ROW_RELEASE="$rel" \
        python3 "$DATASET_DIR/fetch.py" --manifest "$chunk" \
        --lines "$w/lines.jsonl" --files "$w/files.jsonl" --jobs "$DEB_RELEASE_JOBS" \
        || die "$rel $id: the fetch failed"
    L="$(grep -c . "$w/lines.jsonl" 2>/dev/null || true)"; L="${L:-0}"
    F="$(grep -c . "$w/files.jsonl" 2>/dev/null || true)"; F="${F:-0}"
    # The table moved by an earlier, interrupted run keeps its count: that is what is staged.
    [ "$skip" != lines ] || L="$old"
    [ "$skip" != files ] || F="$old"
    for attempt in 1 2 3; do
        create_staging debian_release_lines "$cl" >/dev/null
        create_staging debian_release_files "$cf" >/dev/null
        if { [ "$skip" = lines ] || ch_insert_file "$cl" "$w/lines.jsonl" JSONEachRow \
                    --max_insert_block_size 10000000 --min_insert_block_size_bytes 1073741824; } \
           && { [ "$skip" = files ] || ch_insert_file "$cf" "$w/files.jsonl" JSONEachRow; } \
           && { [ "$skip" = lines ] || [ "$(table_rows "$cl")" = "$L" ]; } \
           && { [ "$skip" = files ] || [ "$(table_rows "$cf")" = "$F" ]; }; then
            break
        fi
        warn "$rel $id: insert attempt $attempt did not stage $L lines and $F files"
        [ "$attempt" -lt 3 ] || die "$rel $id: three failed inserts"
        sleep 60
    done
    rm -rf "$w"
    {
        flock 9
        echo "$id $L $F" > "$pin/inflight"
        [ "$skip" = lines ] || debian_release_move "$cl" "$sl"
        [ "$skip" = files ] || debian_release_move "$cf" "$sf"
        mv "$pin/inflight" "$pin/done/$id"
        rm -f "$pin/partial/$id"
    } 9>"$pin/move.lock"
    ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$cl\`"
    ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$cf\`"
    log "$rel $id: $(printf "%'d" "$L") lines; $(ls "$pin/done" | wc -l) of $(ls "$pin/chunks" | wc -l) chunks done"
}

# debian_release_topup <release> <version> <date> <mirror> <pin>
# A release whose index is unchanged is not reloaded - but some of its packages may have been read
# as nothing: a connection reset mid-tarball ("nothing of it written; the next run refetches it"),
# or, before lib/package-lines.py learned LZW, a .Z tarball under a .gz name (nslint, pcal, satan,
# xbl, libopenusb ...). For a release, "the next run" never came: its fingerprint matched and it
# was skipped. So an unchanged release refetches exactly the packages that have no rows, and adds
# what they yield to the live partitions. Packages whose tarballs are gone from the archive (most
# of potato's) 404 again, which costs a request each.
#
# Which packages: files = 0 in the package table AND no rows of their own in the lines or files
# table - so a run that died after moving rows but before the package table was rebuilt does not
# fetch them twice; the rebuild at the end counts from the live files table and catches up.
debian_release_topup() {
    local rel="$1" ver="$2" date="$3" mirror="$4" pin="$5"
    local w="$WORK_DIR/release-$rel-topup"
    local cl="debian_release_lines_topup_$rel" cf="debian_release_files_topup_$rel"
    local sp="debian_release_packages_topup_$rel" n L F attempt
    rm -rf "$w"; mkdir -p "$w"
    ch_query "SELECT package, version FROM \`$DB\`.debian_release_packages
              WHERE release = '$rel' AND files = 0
                AND (package, version) NOT IN (SELECT package, version FROM \`$DB\`.debian_release_files
                                               WHERE release = '$rel')
                AND (package, version) NOT IN (SELECT DISTINCT package, version FROM \`$DB\`.debian_release_lines
                                               WHERE release = '$rel')
              FORMAT TSV" > "$w/keys.tsv"
    python3 -I -c "
import json, sys
keys = set(tuple(l.rstrip('\n').split('\t')) for l in open(sys.argv[1], encoding='utf-8') if l.strip())
with open(sys.argv[3], 'w', encoding='utf-8') as out:
    for line in open(sys.argv[2], encoding='utf-8'):
        d = json.loads(line)
        if (d['package'], d['version']) in keys:
            out.write(line)
" "$w/keys.tsv" "$pin/manifest.jsonl" "$w/manifest.jsonl"
    n="$(grep -c . "$w/manifest.jsonl" || true)"
    if [ "${n:-0}" = 0 ]; then
        debian_release_topup_packages "$rel"
        rm -rf "$w"; return 0
    fi
    log "$rel: refetching $n source package(s) that were read as nothing"
    DEB_JOBS="$DEB_RELEASE_JOBS" DEB_MIRROR="$mirror" DEB_ROW_RELEASE="$rel" \
        python3 "$DATASET_DIR/fetch.py" --manifest "$w/manifest.jsonl" \
        --lines "$w/lines.jsonl" --files "$w/files.jsonl" --jobs "$DEB_RELEASE_JOBS" \
        || die "$rel: the top-up fetch failed"
    L="$(grep -c . "$w/lines.jsonl" 2>/dev/null || true)"; L="${L:-0}"
    F="$(grep -c . "$w/files.jsonl" 2>/dev/null || true)"; F="${F:-0}"
    if [ "$F" != 0 ]; then
        for attempt in 1 2 3; do
            create_staging debian_release_lines "$cl" >/dev/null
            create_staging debian_release_files "$cf" >/dev/null
            if ch_insert_file "$cl" "$w/lines.jsonl" JSONEachRow \
                   && ch_insert_file "$cf" "$w/files.jsonl" JSONEachRow \
                   && [ "$(table_rows "$cl")" = "$L" ] && [ "$(table_rows "$cf")" = "$F" ]; then
                break
            fi
            warn "$rel top-up: insert attempt $attempt did not stage $L lines and $F files"
            [ "$attempt" -lt 3 ] || die "$rel top-up: three failed inserts"
            sleep 60
        done
        # Lines first: the files are what the selection above treats as "read", so a run that
        # dies between the two moves refetches nothing and the monitor's lines-vs-files check
        # says so.
        debian_release_move "$cl" debian_release_lines
        debian_release_move "$cf" debian_release_files
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$cl\`"
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$cf\`"
    fi
    log "$rel top-up: $(printf "%'d" "$L") lines in $(printf "%'d" "$F") files from $n package(s)"
    debian_release_topup_packages "$rel"
    rm -rf "$w"
}

# debian_release_topup_packages <release>
# Recounts, from the live files table, the packages of a release that say files = 0 but have files,
# and swaps the release's package partition for the corrected one. Nothing to do: nothing changes.
debian_release_topup_packages() {
    local rel="$1" sp="debian_release_packages_topup_$1" stale p
    stale="$(ch_query "SELECT count() FROM \`$DB\`.debian_release_packages
                       WHERE release = '$rel' AND files = 0
                         AND (package, version) IN (SELECT package, version FROM \`$DB\`.debian_release_files
                                                    WHERE release = '$rel')")"
    [ "${stale:-0}" != 0 ] || return 0
    create_staging debian_release_packages "$sp" >/dev/null
    ch_query "INSERT INTO \`$DB\`.\`$sp\`
        SELECT p.* REPLACE (if(t.package != '', t.n_files, p.files) AS files,
                            if(t.package != '', t.n_text, p.text_files) AS text_files,
                            if(t.package != '', t.n_lines, p.lines) AS lines,
                            if(t.package != '', t.n_bytes, p.bytes) AS bytes)
        FROM \`$DB\`.debian_release_packages AS p
        LEFT JOIN (
            SELECT package, version, toUInt32(count()) AS n_files, toUInt32(countIf(skipped = '')) AS n_text,
                   sum(lines) AS n_lines, sum(size) AS n_bytes
            FROM \`$DB\`.debian_release_files
            WHERE release = '$rel'
              AND (package, version) IN (SELECT package, version FROM \`$DB\`.debian_release_packages
                                         WHERE release = '$rel' AND files = 0)
            GROUP BY package, version
        ) AS t ON t.package = p.package AND t.version = p.version
        WHERE p.release = '$rel'"
    [ "$(ch_query "SELECT count() FROM \`$DB\`.\`$sp\`")" = \
      "$(ch_query "SELECT count() FROM \`$DB\`.debian_release_packages WHERE release = '$rel'")" ] \
        || die "$rel top-up: the recounted package table does not have the release's packages"
    for p in $(ch_query "SELECT DISTINCT partition_id FROM system.parts
                         WHERE database = '$DB' AND table = '$sp' AND active"); do
        ch_query "ALTER TABLE \`$DB\`.debian_release_packages REPLACE PARTITION ID '$p' FROM \`$DB\`.\`$sp\`"
    done
    ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$sp\`"
    log "$rel top-up: $stale package(s) recounted"
}

# debian_release_load <codename> <version> <date> <mirror>
debian_release_load() {
    local rel="$1" ver="$2" date="$3" mirror="$4"
    local pin="$STATE_DIR/release-$rel" w="$WORK_DIR/release-$rel"
    local sl="debian_release_lines_staging_$rel" sf="debian_release_files_staging_$rel"
    local sp chunk id L F total pending specs=()

    # The index is pinned for as long as the staging tables exist, so that a resumed run cuts the
    # same chunks: bookworm's and trixie's indexes change with each point release.
    table_exists "$sl" || rm -rf "$pin"
    if [ ! -s "$pin/manifest.jsonl" ]; then
        rm -rf "$pin"; mkdir -p "$pin/done" "$pin/partial"
        log "fetching the source indexes for $ver $rel from $mirror"
        debian_release_indexes "$pin/dists" "$rel" "$mirror" > "$pin/specs"
        mapfile -t specs < "$pin/specs"
        [ "${#specs[@]}" -gt 0 ] || die "$rel: no source index"
        python3 -I "$DATASET_DIR/parse_sources.py" --rows "$pin/packages.jsonl" \
            --manifest "$pin/manifest.jsonl.tmp" "${specs[@]}" >&2
        if [ -n "${DEB_LIMIT:-}" ]; then
            warn "DEB_LIMIT=$DEB_LIMIT: loading a sample of $rel, not the release"
            awk -v n="$DEB_LIMIT" 'NR % int(n) == 1' "$pin/manifest.jsonl.tmp" > "$pin/m.s"
            mv "$pin/m.s" "$pin/manifest.jsonl.tmp"
        fi
        mv "$pin/manifest.jsonl.tmp" "$pin/manifest.jsonl"
        # Every package in the manifest has a row in the package table, read or not, so compare
        # with all of them. Filtering on lines > 0 never matched: each release has a few packages
        # whose archives are empty or unreadable, so every run reloaded every release.
        local live
        live="$(ch_query "SELECT ifNull(groupBitXor(cityHash64(package, version)), 0)
                          FROM \`$DB\`.debian_release_packages WHERE release = '$rel'")"
        if [ "$(debian_fingerprint "$pin/manifest.jsonl")" = "$live" ] && [ "${DEB_FORCE:-0}" != 1 ]; then
            log "$rel is unchanged since it was loaded"
            debian_release_topup "$rel" "$ver" "$date" "$mirror" "$pin"
            rm -rf "$pin"
            return 0
        fi
        create_staging debian_release_lines "$sl" >/dev/null
        create_staging debian_release_files "$sf" >/dev/null
        mkdir -p "$pin/chunks.tmp"
        python3 -I -c "
import json, os, sys
out, cap = sys.argv[2], int(sys.argv[3])
n = acc = 0
f = None
for line in open(sys.argv[1], encoding='utf-8'):
    if f is None or acc >= cap:
        if f:
            f.close()
        f = open(os.path.join(out, 'c%05d.jsonl' % n), 'w', encoding='utf-8')
        n, acc = n + 1, 0
    f.write(line)
    acc += sum(a['size'] for a in json.loads(line)['archives'])
if f:
    f.close()
" "$pin/manifest.jsonl" "$pin/chunks.tmp" "$DEB_RELEASE_CHUNK_BYTES"
        mv "$pin/chunks.tmp" "$pin/chunks"
    else
        log "$rel: resuming against the index pinned at $(date -u -r "$pin/manifest.jsonl" +%FT%TZ)"
        table_exists "$sf" || die "$sf is gone but $sl is not; refusing to guess"
    fi

    # WHAT THE LAST RUN LEFT. The staging tables hold exactly what the markers say, plus - if a
    # run died between moving a chunk's lines and its files - one table's share of one chunk.
    local done_l done_f staged_l staged_f dl df
    done_l="$(debian_release_marker_sum 2 "$pin")"; done_f="$(debian_release_marker_sum 3 "$pin")"
    staged_l="$(table_rows "$sl")"; staged_f="$(table_rows "$sf")"
    dl=$((staged_l - done_l)); df=$((staged_f - done_f))
    if [ -s "$pin/inflight" ]; then
        read -r id L F < "$pin/inflight"
        local ml=no mf=no
        if [ "$dl" = "$L" ] && [ "$L" != 0 ]; then ml=yes; elif [ "$dl" != 0 ]; then die "$sl: $dl unaccounted rows, the chunk in flight had $L"; fi
        if [ "$df" = "$F" ] && [ "$F" != 0 ]; then mf=yes; elif [ "$df" != 0 ]; then die "$sf: $df unaccounted rows, the chunk in flight had $F"; fi
        # A table with nothing to move counts as moved.
        [ "$L" != 0 ] || ml=yes
        [ "$F" != 0 ] || mf=yes
        if [ "$ml" = yes ] && [ "$mf" = yes ]; then
            echo "$id $L $F" > "$pin/done/$id"
        elif [ "$ml" = yes ]; then
            echo "lines $L" > "$pin/partial/$id"
        elif [ "$mf" = yes ]; then
            echo "files $F" > "$pin/partial/$id"
        fi
        rm -f "$pin/inflight"
    elif [ "$dl" != 0 ] || [ "$df" != 0 ]; then
        die "$rel: staging holds $dl lines and $df files no marker accounts for, and nothing was in flight"
    fi

    total="$(ls "$pin/chunks" | wc -l)"
    pending="$(for chunk in "$pin/chunks"/c*.jsonl; do [ -e "$pin/done/$(basename "$chunk" .jsonl)" ] || echo x; done | grep -c . || true)"
    log "$rel: $pending of $total chunk(s) to fetch, $DEB_RELEASE_CHUNKS at a time, $DEB_RELEASE_JOBS streams each"
    # SEVERAL CHUNKS AT ONCE. A chunk is two minutes of fetching and five of inserting - the
    # insert of twenty million JSON lines is the slow half - so one at a time ran at a third of
    # the speed the network allows. Each chunk has its own work directory and its own chunk
    # tables; only the move into staging is taken in turn, under a lock, so there is still at
    # most one chunk in flight for the resume logic above to reconcile.
    local running=0 failed=0
    for chunk in "$pin/chunks"/c*.jsonl; do
        id="$(basename "$chunk" .jsonl)"
        [ ! -e "$pin/done/$id" ] || continue
        debian_release_chunk "$rel" "$mirror" "$pin" "$chunk" "$sl" "$sf" &
        running=$((running + 1))
        if [ "$running" -ge "$DEB_RELEASE_CHUNKS" ]; then
            wait -n || failed=$((failed + 1))
            running=$((running - 1))
        fi
        [ "$failed" = 0 ] || break
    done
    while [ "$running" -gt 0 ]; do
        wait -n || failed=$((failed + 1))
        running=$((running - 1))
    done
    [ "$failed" = 0 ] || die "$rel: $failed chunk(s) failed; the next run resumes"
    # Chunk tables a killed run left behind.
    local t
    for t in $(ch_query "SELECT name FROM system.tables WHERE database = '$DB'
                         AND match(name, '^debian_release_(lines|files)_chunk_$rel(_|\$)')"); do
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$t\`"
    done
    [ "$(table_rows "$sl")" = "$(debian_release_marker_sum 2 "$pin")" ] \
        || die "$sl does not hold the lines the markers account for"
    [ "$(table_rows "$sf")" = "$(debian_release_marker_sum 3 "$pin")" ] \
        || die "$sf does not hold the files the markers account for"

    # The index is the only independent witness: every archive it lists should have produced at
    # least one file row. See debian_run for why this is a threshold.
    local exp="debian_release_archives_expected_$rel" empty narch
    python3 -I -c "
import json, sys
for line in open(sys.argv[1], encoding='utf-8'):
    d = json.loads(line)
    for a in d['archives']:
        print('%s\t%s\t%s' % (d['package'], d['version'], a['archive']))
" "$pin/manifest.jsonl" > "$pin/archives.tsv"
    narch="$(grep -c . "$pin/archives.tsv")"
    ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$exp\`"
    ch_query "CREATE TABLE \`$DB\`.\`$exp\` (package String, version String, archive String)
              ENGINE = MergeTree ORDER BY (package, version) SETTINGS disk = '$(dataset_disk)'"
    ch_insert_file "$exp" "$pin/archives.tsv" TabSeparated
    empty="$(ch_query "
        SELECT count() FROM \`$DB\`.\`$exp\` AS e
        LEFT ANTI JOIN (SELECT DISTINCT package, version, archive FROM \`$DB\`.\`$sf\`) AS f
        USING (package, version, archive)")"
    ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$exp\`"
    log "$rel: $empty of $narch archives produced no rows"
    [ "${empty:-999999}" -le "${DEB_MAX_EMPTY_ARCHIVES:-300}" ] \
        || die "$rel: $empty archives produced nothing; the load is short, refusing to swap"

    log "$rel: building the package table from what was read"
    sp="$(create_staging debian_release_packages "debian_release_packages_staging_$rel")"
    ch --date_time_input_format best_effort --query "INSERT INTO \`$DB\`.\`$sp\`
        SELECT '$rel', '$ver', toDate('$date'),
               p.package, p.version, p.component, p.format, p.section, p.priority, p.maintainer,
               p.uploaders, p.homepage, p.vcs_browser, p.vcs_git, p.standards_version,
               p.architecture, p.binary, p.build_depends, p.build_depends_indep, p.testsuite,
               p.directory, p.archive_bytes,
               ifNull(f.files, 0), ifNull(f.text_files, 0), ifNull(f.lines, 0), ifNull(f.bytes, 0)
        FROM input('package LowCardinality(String), version String, component LowCardinality(String),
                    format LowCardinality(String), section LowCardinality(String),
                    priority LowCardinality(String), maintainer String, uploaders Array(String),
                    homepage String, vcs_browser String, vcs_git String,
                    standards_version LowCardinality(String),
                    architecture Array(LowCardinality(String)), binary Array(String),
                    build_depends Array(String), build_depends_indep Array(String),
                    testsuite Array(LowCardinality(String)), directory String,
                    archive_bytes UInt64, files UInt32, text_files UInt32,
                    lines UInt64, bytes UInt64') AS p
        LEFT JOIN (
            SELECT package, version, count() AS files, countIf(skipped = '') AS text_files,
                   sum(lines) AS lines, sum(size) AS bytes
            FROM \`$DB\`.\`$sf\` GROUP BY package, version
        ) AS f ON f.package = p.package AND f.version = p.version
        FORMAT JSONEachRow" < "$pin/packages.jsonl"

    local nl
    nl="$(table_rows "$sl")"
    replace_partitions_from_staging debian_release_lines "$sl"
    replace_partitions_from_staging debian_release_files "$sf"
    replace_partitions_from_staging debian_release_packages "$sp"
    rm -rf "$pin"
    log "$ver $rel: loaded $(printf "%'d" "$nl") lines from $(ch_query "SELECT count() FROM \`$DB\`.debian_release_packages WHERE release = '$rel'") source packages"
}

# debian_releases_run [<codename>...]: every release, oldest first, or the ones named.
debian_releases_run() {
    local want="$*" line lines rel ver date mirror done=0
    mapfile -t lines <<<"$DEB_RELEASES"
    for line in "${lines[@]}"; do
        read -r rel ver date <<<"$line"
        if [ -n "$want" ] && ! grep -qw "$rel" <<<"$want"; then continue; fi
        if curl -fs -o /dev/null --max-time 120 -A "$DEB_UA" "$DEB_MIRROR/dists/$rel/Release"; then
            mirror="$DEB_MIRROR"
        else
            mirror="$DEB_ARCHIVE"
        fi
        debian_release_load "$rel" "$ver" "$date" "$mirror"
        done=$((done + 1))
    done
    [ "$done" -gt 0 ] || die "no release matches '$want'"
}
