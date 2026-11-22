# CRAN: every line of every package, reloaded whole from the current source tarballs.
#
# 25,962 tarballs, 19.7 GB, about 256 million lines. CRAN publishes `src/contrib/PACKAGES` - the
# index R's own installer reads - and a tarball per package beside it. There is no bulk archive
# and no API; the way to have all of CRAN is to fetch all of CRAN, which is what this does.
#
# **Download from cloud.r-project.org, not cran.r-project.org.** The former is Posit's CDN
# mirror, which exists because every `install.packages()` in the world hits it. The latter is the
# master that the official mirrors rsync from, run by the R Foundation, and pulling 19.7 GB
# through it would be taking from a volunteer service what a CDN is standing right there to give.
# CRAN_JOBS is 6 against that CDN and does not need raising.
#
# Current versions only. CRAN keeps every superseded release under `src/contrib/Archive/`, which
# is several times larger and almost entirely lines that are already here; if it is ever wanted
# it is a second dataset, not a flag on this one.

CRAN_MIRROR="${CRAN_MIRROR:-https://cloud.r-project.org}"
CRAN_UA="${CRAN_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
export CRAN_MIRROR CRAN_UA
CRAN_JOBS="${CRAN_JOBS:-6}"
# Packages per insert. Small enough that a restart loses minutes rather than an hour, large
# enough that the insert is worth starting: a chunk is about ten million lines.
CRAN_CHUNK="${CRAN_CHUNK:-1000}"

CRAN_TABLES=(cran_packages cran_files cran_lines)

# cran_index <dest>   downloads the PACKAGES index
cran_index() {
    curl -fsS --max-time 300 -A "$CRAN_UA" "$CRAN_MIRROR/src/contrib/PACKAGES" -o "$1" \
        || die "could not fetch $CRAN_MIRROR/src/contrib/PACKAGES"
    grep -c '^Package:' "$1" >/dev/null || die "PACKAGES came back empty"
}

# cran_fingerprint <manifest.tsv>  ->  an order-independent hash of every (package, version)
#
# What makes "is there anything new?" answerable without a ledger table. The live table already
# holds the package list, so the two sides can be compared directly: XOR of a hash per row is
# the same number whatever order the rows arrive in, and changes if any package is added,
# removed or bumped. One number against one number, no state kept anywhere.
cran_fingerprint() {
    awk -F'\t' 'NF {printf "%s\t%s\n", $1, $2}' "$1" \
        | chl --query "SELECT groupBitXor(cityHash64(c1, c2)) FROM table" \
              --input-format TabSeparated --structure 'c1 String, c2 String' --output-format TSVRaw
}

# Only packages whose sources were actually read count towards the live fingerprint. A row in
# cran_packages says CRAN offers that version; `lines > 0` says we have it. Without the
# condition a load that wrote the index and then died would fingerprint as complete and every
# later run would decide there was nothing to do.
cran_live_fingerprint() {
    table_exists cran_packages || { echo 0; return; }
    ch_query "SELECT ifNull(groupBitXor(cityHash64(package, version)), 0)
              FROM \`$DB\`.cran_packages WHERE lines > 0"
}

# cran_run - fetch the index, load every package through staging, swap the three tables in.
cran_run() {
    local work="$WORK_DIR" idx="$WORK_DIR/PACKAGES" rows="$WORK_DIR/packages.jsonl"
    local man="$WORK_DIR/manifest.tsv" todo="$WORK_DIR/todo.tsv"
    local s_lines s_files s_packages have chunk n i total

    mkdir -p "$work"
    log "fetching the package index"
    cran_index "$idx"
    python3 "$DATASET_DIR/parse_packages.py" "$idx" --rows "$rows" --manifest "$man" >&2
    total="$(grep -c . "$man")"
    # Smoke tests only. The dataset is CRAN, not a corner of it; this exists so that a change to
    # the extractor can be run end to end in a minute instead of two hours, and a load made with
    # it is not a load of this dataset.
    if [ -n "${CRAN_LIMIT:-}" ]; then
        warn "CRAN_LIMIT=$CRAN_LIMIT: loading a sample, not the dataset"
        head -n "$CRAN_LIMIT" "$man" > "$man.tmp" && mv "$man.tmp" "$man"
        head -n "$CRAN_LIMIT" "$rows" > "$rows.tmp" && mv "$rows.tmp" "$rows"
        total="$CRAN_LIMIT"
    fi

    if [ "$(cran_fingerprint "$man")" = "$(cran_live_fingerprint)" ] && [ "${CRAN_FORCE:-0}" != 1 ]; then
        log "the index is unchanged since the last load; nothing to do"
        return 0
    fi

    awk -F'\t' 'NF {printf "%s\t%s\n", $1, $2}' "$man" > "$WORK_DIR/keys.tsv"
    s_lines="$(resume_staging cran_lines "$WORK_DIR/keys.tsv")"
    s_files="$(resume_staging cran_files "$WORK_DIR/keys.tsv")"
    # The packages table is built last, from the files table, so its per-package totals cannot
    # disagree with what was actually read. Staging it now only to keep the three swaps together.
    s_packages="$(create_staging cran_packages)"

    # Resume: whatever is already in the files staging table is done. The set is read once, from
    # the table itself rather than from a note on this machine, so a run picked up on a different
    # box resumes correctly.
    have="$WORK_DIR/have.txt"
    ch_query "SELECT DISTINCT package FROM \`$DB\`.\`$s_files\`" > "$have" 2>/dev/null || : > "$have"
    if [ -s "$have" ]; then
        log "resuming: $(grep -c . "$have") package(s) already staged"
        awk -F'\t' 'NR==FNR {seen[$1]; next} !($1 in seen)' "$have" "$man" > "$todo"
    else
        cp "$man" "$todo"
    fi

    n="$(grep -c . "$todo" || true)"
    log "$n of $total package(s) to fetch, $CRAN_JOBS at a time"
    rm -rf "$work/chunks"; mkdir -p "$work/chunks"
    split -l "$CRAN_CHUNK" -d -a 4 "$todo" "$work/chunks/c" 2>/dev/null || true
    i=0
    for chunk in "$work/chunks"/c*; do
        [ -s "$chunk" ] || continue
        i=$((i + 1))
        CRAN_JOBS="$CRAN_JOBS" python3 "$DATASET_DIR/fetch.py" --manifest "$chunk" \
            --lines "$work/lines.jsonl" --files "$work/files.jsonl" --jobs "$CRAN_JOBS" \
            || die "chunk $i failed"
        ch_insert_file "$s_lines" "$work/lines.jsonl" JSONEachRow
        ch_insert_file "$s_files" "$work/files.jsonl" JSONEachRow
        rm -f "$work/lines.jsonl" "$work/files.jsonl"
        log "chunk $i: $(printf "%'d" "$(ch_query "SELECT count() FROM \`$DB\`.\`$s_lines\`")") lines staged"
    done

    log "building the package table from what was read"
    # `ch`, not `ch_query`: the latter closes stdin so that an inline INSERT ... VALUES cannot
    # hang waiting for more, and this one feeds the rows in on stdin.
    ch --date_time_input_format best_effort --query "INSERT INTO \`$DB\`.\`$s_packages\`
        SELECT p.package, p.version, p.published, p.license, p.needs_compilation, p.priority,
               p.depends, p.imports, p.suggests, p.linking_to, p.enhances, p.md5sum,
               ifNull(f.files, 0), ifNull(f.text_files, 0), ifNull(f.lines, 0), ifNull(f.bytes, 0)
        FROM input('package LowCardinality(String), version String, published DateTime,
                    license String, needs_compilation UInt8, priority LowCardinality(String),
                    depends Array(String), imports Array(String), suggests Array(String),
                    linking_to Array(String), enhances Array(String), md5sum String,
                    files UInt32, text_files UInt32, lines UInt64, bytes UInt64') AS p
        LEFT JOIN (
            SELECT package, count() AS files, countIf(skipped = '') AS text_files,
                   sum(lines) AS lines, sum(size) AS bytes
            FROM \`$DB\`.\`$s_files\` GROUP BY package
        ) AS f ON f.package = p.package
        FORMAT JSONEachRow" < "$rows"

    replace_from_staging cran_lines "$s_lines"
    replace_from_staging cran_files "$s_files"
    replace_from_staging cran_packages "$s_packages"
    log "loaded $(printf "%'d" "$(table_rows cran_lines)") lines from $(table_rows cran_packages) packages"
}
