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

    ch_query "SELECT DISTINCT package FROM \`$DB\`.\`$s_files\`" > "$have" 2>/dev/null || : > "$have"
    if [ -s "$have" ]; then
        log "resuming: $(grep -c . "$have") package(s) already staged"
        python3 -c "
import json, sys
have = set(l.strip() for l in open(sys.argv[1], encoding='utf-8') if l.strip())
out = open(sys.argv[3], 'w', encoding='utf-8')
for line in open(sys.argv[2], encoding='utf-8'):
    if json.loads(line)['package'] not in have:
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
