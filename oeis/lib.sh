# The Online Encyclopedia of Integer Sequences. https://oeis.org/
#
# Neil Sloane began collecting integer sequences on punched cards in 1964; the OEIS now holds
# 400,379 of them and is the reference work of its field. CC BY-SA 4.0, and the OEIS Foundation
# publishes a complete git export of the database, regenerated daily.
#
# THE SOURCE IS THE GIT EXPORT, NOT stripped.gz. OEIS publishes two convenient bulk files -
# stripped.gz with the terms and names.gz with the names - and neither carries the OFFSET, which
# is the index of a sequence's first term. Without it the only honest index column is "position
# in the published list", which is not n: A000040 is 1-indexed because there is no zeroth prime,
# A000004 starts at 0, and a few sequences start negative. The git export has the %O line, so it
# is what this reads - one 207 MB tarball against two smaller ones, for a column that is right.
#
# B-FILES ARE NOT LOADED. Many entries have a b-file extending them to thousands of terms, and
# the export references them but keeps their contents in Git LFS, excluded from a clone by
# default and running to many gigabytes on the OEIS Foundation's own server. Fetching 400,000 of
# them individually is not something to do to a volunteer-funded project. What is here is the
# terms the entry itself publishes: 44.5 per sequence on average.

OEIS_TARBALL="${OEIS_TARBALL:-https://codeload.github.com/oeis/oeisdata/tar.gz/refs/heads/main}"

# oeis_load - fetch, convert and replace all three tables.
oeis_load() {
    local tar="$WORK_DIR/oeisdata.tar.gz" prefix="$WORK_DIR/oeis"
    FETCH_FORCE=1 fetch "$OEIS_TARBALL" "$tar" || die "the OEIS export could not be downloaded"
    log "$(numfmt --to=iec "$(stat -c %s "$tar")") of git export"

    local stats="$WORK_DIR/convert.stats"
    rm -f "$prefix".*.tsv
    if ! python3 "$DATASET_DIR/convert.py" "$tar" "$prefix" 2> "$stats"; then
        warn "the converter failed: $(tail -3 "$stats" | tr '\n' ' ')"
        rm -f "$tar" "$prefix".*.tsv "$stats"; die "conversion failed"
    fi
    rm -f "$tar"
    log "$(tr '\n' ' ' < "$stats")"

    # Anchored at the start of a line: the converter prints one key per line precisely so that
    # `terms=` cannot be matched inside `sequences_without_terms=`.
    local n_seq n_terms n_big
    n_seq="$(sed -n 's/^sequences=//p' "$stats")"
    n_terms="$(sed -n 's/^terms=//p' "$stats")"
    n_big="$(sed -n 's/^too_big_for_int256=//p' "$stats")"
    rm -f "$stats"

    # The encyclopedia does not shrink. A conversion that produced a fraction of what it should
    # have is a parse that stopped understanding the format, and replacing the tables with it
    # would be worse than leaving yesterday's in place.
    [ "${n_seq:-0}" -gt 300000 ]  || die "only ${n_seq:-0} sequences parsed; not replacing the tables"
    [ "${n_terms:-0}" -gt 10000000 ] || die "only ${n_terms:-0} terms parsed; not replacing the tables"

    # NULL for a term too large for an Int256 is written as \N, which is the TSV convention and
    # has to be enabled explicitly or it arrives as the two-character string.
    full_load_file oeis "$prefix.terms.tsv" TSV --input_format_null_as_default 0
    full_load_file oeis_sequences "$prefix.sequences.tsv" TSV
    full_load_file oeis_keywords "$prefix.keywords.tsv" TSV
    rm -f "$prefix".*.tsv
    log "$(printf "%'d" "${n_terms:-0}") terms, of which $(printf "%'d" "${n_big:-0}") do not fit an Int256"
}

################################################################################
# The b-files: every term OEIS publishes, not just the sixty that fit on screen.
################################################################################
#
# 218,086 of the 400,379 sequences have a b-file and they total 29 GB - about a hundred times
# the terms in the entries themselves. They are not in any bulk download: the git export carries
# only Git LFS pointers, and `git lfs fetch` against oeis.org enumerated for ten minutes without
# transferring a single object, so this fetches them over plain HTTPS from the public URL the
# entry itself links to.
#
# WHICH MEANS 218,086 REQUESTS TO A VOLUNTEER-FUNDED SERVER, and oeis.org says in its robots.txt
# exactly how fast it will accept them:
#
#     User-Agent: *
#     Crawl-Delay: 10
#
# Ten seconds between requests. ONE request per ten seconds in total, not per worker - a
# crawl-delay is a property of the server, not of each client connection - so the concurrency
# here is fixed at one and cannot be configured up.
#
# That makes a full crawl 218,086 x 10s = TWENTY-FIVE DAYS. That is not a problem to be
# engineered around; it is the price of the data, set by the people who pay for the server. The
# crawl runs in slices with a time budget per run, the ledger remembers what is done, and it
# finishes when it finishes.
#
# The delay is READ FROM robots.txt at run time rather than hard-coded, so that if the OEIS
# Foundation changes its mind in either direction we follow. OEIS_BFILE_PAUSE overrides it only
# upwards: a value below the published crawl-delay is ignored.
#
# This was learned the hard way. The first version of this loader ran two workers a third of a
# second apart - sixty times faster than permitted - and oeis.org answered with HTTP 429. Worse,
# that version treated a 429 as "file unavailable", skipped it, and would have recorded the slice
# as complete with sequences silently missing. A rate limit is now a reason to wait and retry,
# and a persistent one aborts the slice rather than recording a hole as data.

OEIS_BFILE_BASE="${OEIS_BFILE_BASE:-https://oeis.org}"
# Fixed at one. A crawl-delay bounds the server's total request rate, so parallel workers would
# violate it however long each one sleeps.
OEIS_BFILE_JOBS=1
OEIS_BFILE_PAUSE="${OEIS_BFILE_PAUSE:-0}"       # 0 means "whatever robots.txt asks for"
OEIS_BFILE_SECONDS="${OEIS_BFILE_SECONDS:-18000}"   # time budget for one run, default five hours
OEIS_USER_AGENT="${OEIS_USER_AGENT:-ClickHouse datasets collection (+https://github.com/ClickHouse/datasets)}"

# oeis_crawl_delay - the delay oeis.org asks for, from its own robots.txt. Never less than it,
# and never less than one second even if the file disappears or stops saying.
oeis_crawl_delay() {
    local f="$WORK_DIR/robots.txt" published=10
    if [ ! -s "$f" ]; then
        curl -sS --max-time 60 -A "$OEIS_USER_AGENT" "$OEIS_BFILE_BASE/robots.txt" -o "$f" 2>/dev/null || true
    fi
    if [ -s "$f" ]; then
        local d
        d="$(awk 'BEGIN{IGNORECASE=1} /^crawl-delay:/ {print $2; exit}' "$f" | tr -cd '0-9')"
        [ -z "$d" ] || published="$d"
    fi
    # The override may only slow it down.
    if [ "${OEIS_BFILE_PAUSE:-0}" != 0 ] && [ "${OEIS_BFILE_PAUSE%%.*}" -gt "$published" ] 2>/dev/null; then
        echo "$OEIS_BFILE_PAUSE"
    else
        echo "$published"
    fi
}

# oeis_fetch_bfile <a_number padded> <dest> -> 0 fetched, 1 genuinely absent, 2 rate limited
#
# A 429 is NOT a missing file. The first version of this loader conflated the two and would have
# written slices to the ledger with sequences quietly missing from them, which is precisely the
# failure this collection's ledgers exist to catch. Here a 429 backs off and retries, and if the
# server is still saying no after several attempts it returns 2, which aborts the whole slice.
oeis_fetch_bfile() {
    local padded="$1" dest="$2" attempt code
    for attempt in 1 2 3 4 5; do
        code="$(curl -sS --max-time 300 --compressed -A "$OEIS_USER_AGENT" \
                -o "$dest" -w '%{http_code}' \
                "$OEIS_BFILE_BASE/A$padded/b$padded.txt" 2>/dev/null || echo 000)"
        case "$code" in
            200) [ -s "$dest" ] && return 0
                 warn "A$padded: 200 with an empty body" ;;
            404) rm -f "$dest"; return 1 ;;
            429) log "A$padded: rate limited, waiting $((attempt * 60))s"
                 rm -f "$dest"; sleep $((attempt * 60)); continue ;;
            *)   warn "A$padded: HTTP $code" ;;
        esac
        rm -f "$dest"
        sleep $((attempt * 30))
    done
    return 2
}

# oeis_bfile_manifest <tarball> <dest> - 'a_number<TAB>bytes' for every b-file, from the pointers.
oeis_bfile_manifest() {
    local tar="$1" dest="$2"
    [ -s "$dest" ] || python3 - "$tar" "$dest" <<'PY'
import re, sys, tarfile
size_re = re.compile(rb'^size (\d+)$', re.M)
name_re = re.compile(r'/files/A\d{3}/b(\d{6})\.txt$')
n = 0
with tarfile.open(sys.argv[1], 'r|gz') as tar, open(sys.argv[2], 'w') as out:
    for m in tar:
        if not m.isfile():
            continue
        g = name_re.search(m.name)
        if not g:
            continue
        fh = tar.extractfile(m)
        if fh is None:
            continue
        mm = size_re.search(fh.read(400))
        out.write('%d\t%d\n' % (int(g.group(1)), int(mm.group(1)) if mm else 0))
        n += 1
sys.stderr.write('b-files in the export: %d\n' % n)
PY
    [ -s "$dest" ] || die "the manifest is empty; the export's file tree is not what it was"
    echo "$dest"
}

# oeis_bfile_parse - stdin is a b-file, stdout is TSV. Pure text, so it goes through awk.
#
# A b-file is two columns, `n a(n)`, one pair per line, with `#` comments and occasional blank
# lines. Nothing else is legal and anything else is skipped. The Int256 test cannot be done in
# awk - the numbers are far too large for a double - so it is done by digit count first and
# refined in ClickHouse: a value of more than 77 digits certainly does not fit, and the loader
# re-checks the 77-digit boundary cases when it inserts.

# oeis_load_bfile_slice <prefix>
# One directory of the export - a thousand A-numbers, about six hundred b-files - fetched,
# parsed, inserted and recorded.
oeis_load_bfile_slice() {
    local prefix="$1"
    local lo=$(( 10#${prefix#A} * 1000 ))
    local hi=$(( lo + 999 ))
    local man="$WORK_DIR/bfile-manifest.tsv"
    [ -s "$man" ] || die "no b-file manifest; run the populate script rather than this directly"

    local dir="$WORK_DIR/bf-$prefix"
    rm -rf "$dir"; mkdir -p "$dir"
    local tsv="$dir/terms.tsv"
    : > "$tsv"

    # The slice's own share of the manifest, cut out once with awk. Re-reading all 218,086 lines
    # in a bash while-loop for each of 396 slices is eighty-six million iterations of shell.
    local slice_man="$dir/manifest.tsv"
    awk -F'\t' -v lo="$lo" -v hi="$hi" '$1 >= lo && $1 <= hi' "$man" > "$slice_man"

    local delay; delay="$(oeis_crawl_delay)"
    local deadline=$(( $(date +%s) + ${OEIS_BFILE_SECONDS:-18000} ))

    local files=0 bytes=0 missing=0 a sz got rc
    while IFS=$'\t' read -r a sz; do
        # A run has a time budget so that a cron invocation stops politely rather than
        # overlapping the next one. An unfinished slice is simply not recorded, and the next run
        # starts it again from the beginning.
        if [ "$(date +%s)" -ge "$deadline" ]; then
            log "$prefix: out of time for this run; the slice will be redone"
            rm -rf "$dir"; return 0
        fi
        local padded; padded="$(printf '%06d' "$a")"
        local out="$dir/b$padded.txt"
        sleep "$delay"
        rc=0; oeis_fetch_bfile "$padded" "$out" || rc=$?
        if [ "$rc" = 2 ]; then
            warn "$prefix: oeis.org is rate limiting; abandoning the slice rather than recording a hole"
            rm -rf "$dir"; return 1
        fi
        if [ "$rc" = 1 ]; then
            # The export's pointer said there was a b-file and the server says there is not.
            # Rare, and worth counting rather than ignoring.
            missing=$((missing + 1)); continue
        fi
        got="$(stat -c %s "$out")"
        # The pointer said how big it should be. A short file is a truncated transfer, not a
        # short sequence, and loading it would silently lose terms off the end.
        if [ "$sz" -gt 0 ] && [ "$got" -lt "$(( sz * 9 / 10 ))" ]; then
            warn "A$padded: got $got bytes, the export's pointer says $sz; skipping"
            rm -f "$out"; continue
        fi
        files=$((files + 1)); bytes=$((bytes + got))
        awk -v a="$a" '
            /^[[:space:]]*#/ { next }
            NF >= 2 && $1 ~ /^-?[0-9]+$/ && $2 ~ /^-?[0-9]+$/ {
                v = $2
                d = v; sub(/^-/, "", d)
                print a "\t" $1 "\t" (length(d) > 77 ? "\\N" : v) "\t" v
            }' "$out" >> "$tsv"
        rm -f "$out"
    done < "$slice_man"

    if [ "$files" = 0 ]; then
        ch_query "INSERT INTO \`$DB\`.oeis_bfiles_loaded
                  (prefix, files, terms, terms_loaded, too_big_for_int256, bytes)
                  VALUES ('$prefix', 0, 0, 0, 0, 0)" >/dev/null
        rm -rf "$dir"; return 0
    fi

    local terms big
    terms="$(wc -l < "$tsv")"
    big="$(awk -F'\t' '$3 == "\\N"' "$tsv" | wc -l)"

    local s qid loaded
    s="$(oeis_staging oeis_bfiles "$prefix")"
    qid="oeis-bf-$prefix-$(date -u +%s)"
    if ! ch --input_format_null_as_default 0 --query_id "$qid" \
            --query "INSERT INTO \`$DB\`.\`$s\` FORMAT TSV" < "$tsv"; then
        warn "$prefix: the insert failed"
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; rm -rf "$dir"; return 1
    fi
    loaded="$(inserted_rows "$qid")"
    if [ "${loaded:-0}" != "$terms" ]; then
        warn "$prefix: $loaded of $terms terms reached the table; not swapping it in"
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; rm -rf "$dir"; return 1
    fi
    oeis_swap oeis_bfiles "$s"
    rm -rf "$dir"

    ch_query "INSERT INTO \`$DB\`.oeis_bfiles_loaded
              (prefix, files, terms, terms_loaded, too_big_for_int256, bytes)
              VALUES ('$prefix', $files, $terms, $loaded, $big, $bytes)" >/dev/null
    log "$prefix: $(printf "%'d" "$files") b-files, $(printf "%'d" "$terms") terms, $(numfmt --to=iec "$bytes")"
}

# oeis_staging <table> <tag> - a staging table nobody else will use. lib/common.sh names it
# <table>_staging, which is one name per table and a collision under xargs -P.
oeis_staging() {
    local t="$1" tag="$2"
    local s="${t}_staging_$(printf '%s' "$tag" | tr -c 'a-zA-Z0-9' '_')"
    ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"
    ch_query "CREATE TABLE \`$DB\`.\`$s\` AS \`$DB\`.\`$t\`"
    echo "$s"
}

# oeis_swap <table> <staging> - replace only the partitions the staging table holds.
# A slice is a thousand A-numbers and the table partitions by exactly that, so a slice is one
# partition and the swap is atomic. It refuses if a slice ever produced more than one.
oeis_swap() {
    local t="$1" s="$2" p parts
    compact_staging "$s"
    parts="$(ch_query "SELECT DISTINCT partition_id FROM system.parts
                       WHERE database = '$DB' AND table = '$s' AND active ORDER BY 1")"
    [ -n "$parts" ] || { ch_query "DROP TABLE \`$DB\`.\`$s\`"; return 1; }
    if [ "$(wc -l <<<"$parts")" != 1 ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"
        die "$t: one slice produced $(wc -l <<<"$parts") partitions; refusing to swap"
    fi
    for p in $parts; do
        if ch_query "SELECT count() FROM system.parts WHERE database = '$DB' AND table = '$t'
                     AND active AND partition_id = '$p'" | grep -qv '^0$'; then
            ch_query "ALTER TABLE \`$DB\`.\`$t\` REPLACE PARTITION ID '$p' FROM \`$DB\`.\`$s\`"
        else
            ch_query "ALTER TABLE \`$DB\`.\`$s\` MOVE PARTITION ID '$p' TO TABLE \`$DB\`.\`$t\`"
        fi
    done
    ch_query "DROP TABLE \`$DB\`.\`$s\`"
}
