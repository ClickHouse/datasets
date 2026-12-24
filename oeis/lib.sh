# The Online Encyclopedia of Integer Sequences. https://oeis.org/
#
# Neil Sloane began collecting integer sequences on punched cards in 1964; the OEIS now holds
# 400,379 of them and is the reference work of its field. CC BY-SA 4.0, and the OEIS Foundation
# publishes a complete git export of the database, regenerated daily.
#
# The source is the git export, not stripped.gz. OEIS publishes two convenient bulk files -
# stripped.gz with the terms and names.gz with the names - and neither carries the OFFSET, which
# is the index of a sequence's first term. Without it the only honest index column is "position
# in the published list", which is not n: A000040 is 1-indexed because there is no zeroth prime,
# A000004 starts at 0, and a few sequences start negative. The git export has the %O line, so it
# is what this reads - one 207 MB tarball against two smaller ones, for a column that is right.
#
# B-files are the second half of this file. The export carries only Git LFS pointers to them, so
# they are fetched one at a time from oeis.org into tables of their own.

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
# Which means 218,086 requests to a volunteer-funded server, and oeis.org says in its robots.txt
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
# crawl has a time budget per run, the ledger remembers what is done, and it finishes when it
# finishes. (It did, on 2026-12-10. What runs now is the daily difference.)
#
# The delay is READ FROM robots.txt at run time rather than hard-coded, so that if the OEIS
# Foundation changes its mind in either direction we follow. OEIS_BFILE_PAUSE overrides it only
# upwards: a value below the published crawl-delay is ignored.
#
# This was learned the hard way. The first version of this loader ran two workers a third of a
# second apart - sixty times faster than permitted - and oeis.org answered with HTTP 429. Worse,
# that version treated a 429 as "file unavailable" and skipped it. A rate limit is now a reason to
# wait and retry, and a persistent one ends the run's crawl. A file is recorded only once its
# terms are in the table, so whatever was not fetched is asked for again next time.

OEIS_BFILE_BASE="${OEIS_BFILE_BASE:-https://oeis.org}"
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
# recorded sequences as loaded that were quietly missing, which is precisely the
# failure this collection's ledgers exist to catch. Here a 429 backs off and retries, and if the
# server is still saying no after several attempts it returns 2, which ends the crawl.
OEIS_LAST_CODE=""
oeis_fetch_bfile() {
    local padded="$1" dest="$2" attempt code
    # Eight attempts, and the backoff is a minute a step whatever went wrong. The earlier five
    # attempts with a 30-second step gave the server only about seven minutes to come back, and
    # on 2026-10-29 that was not enough: a run died on a string of HTTP 000 - curl getting no
    # response at all, which is a network or a front-end problem and not a rate limit - and threw
    # away a slice that was most of the way done. oeis.org was serving that exact b-file again in
    # 80 ms two days later, so the outage was transient and patience was all that was missing.
    # Eight steps of a minute each is 36 minutes of waiting before giving up, against a crawl
    # that takes weeks; the trade is obviously worth it.
    for attempt in 1 2 3 4 5 6 7 8; do
        code="$(curl -sS --max-time 300 --compressed -A "$OEIS_USER_AGENT" \
                -o "$dest" -w '%{http_code}' \
                "$OEIS_BFILE_BASE/A$padded/b$padded.txt" 2>/dev/null || echo 000)"
        OEIS_LAST_CODE="$code"
        case "$code" in
            200) [ -s "$dest" ] && return 0
                 warn "A$padded: 200 with an empty body" ;;
            404) rm -f "$dest"; return 1 ;;
            429) log "A$padded: rate limited, waiting $((attempt * 60))s"
                 rm -f "$dest"; sleep $((attempt * 60)); continue ;;
            000) warn "A$padded: no response from oeis.org, waiting $((attempt * 60))s" ;;
            *)   warn "A$padded: HTTP $code" ;;
        esac
        rm -f "$dest"
        sleep $((attempt * 60))
    done
    return 2
}

# oeis_bfile_manifest <tarball> <dest> - 'a_number<TAB>bytes<TAB>sha256' for every b-file, from
# the LFS pointers.
oeis_bfile_manifest() {
    local tar="$1" dest="$2"
    python3 - "$tar" "$dest" <<'PY' || die "could not read the b-file pointers"
import re, sys, tarfile
size_re = re.compile(rb'^size (\d+)$', re.M)
oid_re = re.compile(rb'^oid sha256:([0-9a-f]{64})$', re.M)
name_re = re.compile(r'/files/A\d{3}/b(\d{6})\.txt$')
with tarfile.open(sys.argv[1], 'r|gz') as tar, open(sys.argv[2], 'w') as out:
    for m in tar:
        g = name_re.search(m.name) if m.isfile() else None
        if not g:
            continue
        text = tar.extractfile(m).read(400)
        size, oid = size_re.search(text), oid_re.search(text)
        if not size or not oid:
            sys.exit('%s is not an LFS pointer' % m.name)
        out.write('%d\t%d\t%s\n' % (int(g[1]), int(size[1]), oid[1].decode()))
PY
    # An export that lost its file tree would otherwise read as every b-file being withdrawn.
    [ "$(wc -l < "$dest")" -gt 200000 ] || die "only $(wc -l < "$dest") b-files in the export; its file tree is not what it was"
}

# oeis_bfile_parse <a_number> <file> - the file as TSV. Pure text, so it goes through awk.
#
# A b-file is two columns, `n a(n)`, one pair per line, with `#` comments and occasional blank
# lines. Nothing else is legal and anything else is skipped.
#
# THE Int256 TEST CANNOT BE DONE IN awk and must not be done by digit count. awk has only
# doubles, so the parse below prejudges on length - anything over 77 digits certainly does not
# fit - and that is a filter, not the test. Int256 holds up to 5.79e76, which is a 77-digit
# number, so SOME 77-digit values fit and some do not. 2,838 terms that do not were loaded as
# wrapped negatives before this was caught, because the insert was a plain FORMAT TSV and the
# refinement this comment used to promise did not exist.
#
# The exact test is the round trip in oeis_bfile_select below. It has to be a round trip:
# toInt256OrNull does NOT return NULL on overflow, it silently wraps, so comparing the formatted
# result against the original digits is the only thing that can tell a fit from a wrap.

# oeis_bfile_select <tsv> - the insert, with the exact Int256 test.
#
# Column 3 of the TSV is awk's length-based guess and is deliberately ignored here; `value` is
# derived from the digits themselves. The round trip is the whole point: toInt256OrNull wraps
# rather than failing on an out-of-range value, so toString(toInt256OrNull(x)) = x is what
# separates a number that fits from one that silently became negative.
oeis_bfile_select() {
    cat <<SQL
SELECT a_number, n,
       if(toString(toInt256OrNull(value_str)) = value_str, toInt256OrNull(value_str), NULL) AS value,
       value_str
FROM file('$1', TSV, 'a_number UInt32, n Int32, awk_guess String, value_str String')
SQL
}

oeis_bfile_parse() {
    # Some have Windows line endings, and a term followed by \r is not a number: A291195 was
    # loaded as nothing.
    awk -v a="$1" '
        { sub(/\r$/, "") }
        /^[[:space:]]*#/ { next }
        NF >= 2 && $1 ~ /^-?[0-9]+$/ && $2 ~ /^-?[0-9]+$/ {
            v = $2
            d = v; sub(/^-/, "", d)
            print a "\t" $1 "\t" (length(d) > 77 ? "\\N" : v) "\t" v
        }' "$2"
}

# The export the first crawl worked from. That crawl kept no hashes, so its files are recorded as
# this version. It ran until 2026-12-10, so some were fetched newer than that; those are fetched
# once more than necessary, which is the safe direction to be wrong in.
OEIS_BASELINE="${OEIS_BASELINE:-https://codeload.github.com/oeis/oeisdata/tar.gz/e7d0073e1821c22d958e90d1f90e08005a00efd6}"

# oeis_bfiles_seed - fills an empty file ledger from the table the first crawl left.
oeis_bfiles_seed() {
    [ "$(table_rows oeis_bfiles_files)" = 0 ] || return 0
    [ "$(table_rows oeis_bfiles)" != 0 ] || return 0
    log "seeding the b-file ledger from the export of 2026-10-17"
    local tar="$WORK_DIR/baseline.tar.gz" man="$WORK_DIR/baseline.tsv" have="$WORK_DIR/have.tsv"
    FETCH_FORCE=1 fetch "$OEIS_BASELINE" "$tar" || die "the baseline export could not be downloaded"
    oeis_bfile_manifest "$tar" "$man"
    ch_query "SELECT a_number, count() FROM \`$DB\`.oeis_bfiles GROUP BY a_number" > "$have"
    awk -F'\t' -v OFS='\t' 'NR == FNR { t[$1] = $2; next } $1 in t { print $1, $3, $2, t[$1] }' \
        "$have" "$man" > "$WORK_DIR/seed.tsv"
    ch --query "INSERT INTO \`$DB\`.oeis_bfiles_files (a_number, oid, bytes, terms) FORMAT TSV" < "$WORK_DIR/seed.tsv"
    log "$(wc -l < "$WORK_DIR/seed.tsv") b-files recorded"
    rm -f "$tar" "$man" "$have" "$WORK_DIR/seed.tsv"
}

# oeis_bfiles_refresh - fetch what changed, then apply it.
oeis_bfiles_refresh() {
    oeis_bfiles_seed

    local tar="$WORK_DIR/oeisdata.tar.gz" man="$WORK_DIR/manifest.tsv"
    local ledger="$WORK_DIR/ledger.tsv" todo="$WORK_DIR/todo.tsv" gone="$WORK_DIR/gone.tsv"
    FETCH_FORCE=1 fetch "$OEIS_TARBALL" "$tar" || die "the OEIS export could not be downloaded"
    oeis_bfile_manifest "$tar" "$man"
    rm -f "$tar"
    ch_query "SELECT a_number, oid FROM \`$DB\`.oeis_bfiles_files FINAL WHERE oid != ''" > "$ledger"
    awk -F'\t' 'FILENAME == ARGV[1] { have[$1] = $2; next } have[$1] != $3' "$ledger" "$man" > "$todo"
    awk -F'\t' 'FILENAME == ARGV[1] { listed[$1]; next } !($1 in listed) { print $1 }' "$man" "$ledger" > "$gone"
    # Withdrawals are a few a month. Hundreds at once is an export to look at, not to follow.
    [ "$(wc -l < "$gone")" -le 500 ] || die "$(wc -l < "$gone") b-files left the export at once; not deleting them"

    # Fetched files wait here until they are applied, named by version, so an interrupted run
    # does not ask oeis.org for them again.
    local dir="$WORK_DIR/files"; mkdir -p "$dir"
    rm -f "$WORK_DIR/robots.txt"
    local delay deadline refused=0 absent=0 short=0 n=0 a sz oid out got rc
    delay="$(oeis_crawl_delay)"
    deadline=$(( $(date +%s) + OEIS_BFILE_SECONDS ))
    log "$(wc -l < "$todo") b-file(s) to fetch, $(wc -l < "$gone") withdrawn; ${delay}s between requests (from robots.txt)"

    local terms="$WORK_DIR/terms.tsv" files="$WORK_DIR/files.tsv"
    : > "$terms"; : > "$files"
    while IFS=$'\t' read -r a sz oid; do
        out="$dir/$a.$oid"
        if [ ! -s "$out" ]; then
            [ "$(date +%s)" -lt "$deadline" ] || { log "out of time for this run; the rest is for the next one"; break; }
            [ "$n" -lt "${OEIS_BFILE_LIMIT:-1000000}" ] || break
            n=$((n + 1))
            sleep "$delay"
            rc=0; oeis_fetch_bfile "$(printf '%06d' "$a")" "$out.part" || rc=$?
            if [ "$rc" = 2 ]; then
                warn "oeis.org would not serve A$a (last: HTTP ${OEIS_LAST_CODE:-?}); stopping here"
                refused=1; break
            fi
            # Neither of these is recorded, so both are asked for again next time.
            #
            # For a sequence without a b-file oeis.org makes one up from the entry and says so in
            # the first line. Those are the entry's own terms, which `oeis` already has.
            if [ "$rc" = 1 ] || head -n 1 "$out.part" | grep -q 'synthesized from sequence entry'; then
                absent=$((absent + 1)); rm -f "$out.part"; continue
            fi
            # The hash settles it, not the size: some pointers state a size that is wrong by a
            # factor of ten beside a hash that is right (A369233), and the first crawl skipped
            # those files as truncated. Without a match, the site may simply be newer than the
            # export; but then a file much shorter than its pointer says is a truncated transfer.
            got="$(stat -c %s "$out.part")"
            if [ "$(sha256sum < "$out.part" | cut -d' ' -f1)" != "$oid" ] && [ "$got" -lt $(( sz * 9 / 10 )) ]; then
                warn "A$a: got $got bytes, the export's pointer says $sz; skipping"
                short=$((short + 1)); rm -f "$out.part"; continue
            fi
            mv "$out.part" "$out"
        fi
        oeis_bfile_parse "$a" "$out" > "$terms.one"
        [ -s "$terms.one" ] || { warn "A$a: no terms in $(stat -c %s "$out") bytes; skipping"; continue; }
        cat "$terms.one" >> "$terms"
        printf '%s\t%s\t%s\n' "$a" "$oid" "$(stat -c %s "$out")" >> "$files"
    done < "$todo"
    awk -v OFS='\t' '{ print $1, "", 0 }' "$gone" >> "$files"
    [ "$absent" = 0 ] || log "$absent b-file(s) the export lists and oeis.org does not have"

    if [ -s "$files" ]; then
        oeis_bfiles_apply "$terms" "$files"
        log "done: $(wc -l < "$files") b-file(s) applied, $(table_rows oeis_bfiles) terms in the table"
    else
        log "nothing to apply"
    fi
    rm -rf "$dir" "$terms" "$terms.one" "$files" "$ledger" "$todo" "$gone" "$man"
    [ "$refused" = 0 ] || return 1
}

# oeis_bfiles_apply <terms tsv> <files tsv>
# Makes the table hold exactly these versions of these files, by writing only the rows that
# differ: most changes extend a file, and then nothing is deleted. Every step compares with the
# table as it is, and the ledger is written last, so a run that dies half way is simply repeated.
oeis_bfiles_apply() {
    local terms="$1" files="$2" s f t="\`$DB\`.oeis_bfiles" n stale
    s="$(create_staging oeis_bfiles)"
    f="$(create_staging oeis_bfiles_files)"
    if [ -s "$terms" ]; then
        # An index given twice keeps its first value; the table has one row per term.
        ch_insert_local "$s" "$(oeis_bfile_select "$terms") LIMIT 1 BY a_number, n" --input_format_null_as_default 0
    fi
    ch_insert_local "$f" "
        WITH counts AS (SELECT c1 AS a, uniqExact(c2) AS terms
                        FROM file('$terms', TSV, 'c1 UInt32, c2 Int32, c3 String, c4 String') GROUP BY a)
        SELECT f.a_number AS a_number, f.oid AS oid, f.bytes AS bytes, c.terms AS terms, now() AS loaded_at
        FROM file('$files', TSV, 'a_number UInt32, oid String, bytes UInt64') f
        LEFT JOIN counts c ON c.a = f.a_number"
    n="$(ch_query "SELECT (SELECT count() FROM \`$DB\`.\`$s\`) = (SELECT sum(terms) FROM \`$DB\`.\`$f\`)
                      AND (SELECT count() FROM \`$DB\`.\`$f\`) = $(wc -l < "$files")
                      AND (SELECT countIf(oid != '' AND terms = 0) FROM \`$DB\`.\`$f\`) = 0")"
    [ "$n" = 1 ] || die "the staged b-files are not what was parsed; nothing was changed"

    local differs="a_number IN (SELECT a_number FROM \`$DB\`.\`$f\`)
        AND (a_number, n, value_str) NOT IN (
            SELECT a_number, n, value_str FROM \`$DB\`.\`$s\`
            WHERE a_number IN (SELECT a_number FROM \`$DB\`.oeis_bfiles_files))"
    stale="$(ch_query "SELECT count() FROM $t WHERE $differs")"
    if [ "$stale" != 0 ]; then
        log "deleting $stale term(s) that OEIS changed or withdrew"
        ch_query "DELETE FROM $t WHERE $differs SETTINGS lightweight_deletes_sync = 2" --max_execution_time 0
    fi
    ch_query "INSERT INTO $t SELECT * FROM \`$DB\`.\`$s\`
              WHERE (a_number, n) NOT IN (
                  SELECT a_number, n FROM $t WHERE a_number IN (SELECT a_number FROM \`$DB\`.\`$f\`))"
    n="$(ch_query "SELECT (SELECT count() FROM $t WHERE a_number IN (SELECT a_number FROM \`$DB\`.\`$f\`))
                        = (SELECT sum(terms) FROM \`$DB\`.\`$f\`)")"
    [ "$n" = 1 ] || die "the table does not hold the terms that were staged; the ledger is unchanged and the next run repeats this"

    ch_query "INSERT INTO \`$DB\`.oeis_bfiles_files SELECT * FROM \`$DB\`.\`$f\`"
    # The per-thousand summary, for the thousands that changed: `terms` from the parser's
    # counts, `terms_loaded` from the table.
    ch_query "INSERT INTO \`$DB\`.oeis_bfiles_loaded
              (prefix, files, terms, terms_loaded, too_big_for_int256, bytes)
              WITH touched AS (SELECT DISTINCT intDiv(a_number, 1000) FROM \`$DB\`.\`$f\`)
              SELECT concat('A', leftPad(toString(l.k), 3, '0')), l.files, l.terms, r.loaded, r.big, l.bytes
              FROM (SELECT intDiv(a_number, 1000) AS k, countIf(oid != '') AS files,
                           sum(e.terms) AS terms, sum(e.bytes) AS bytes
                    FROM \`$DB\`.oeis_bfiles_files AS e FINAL WHERE k IN (touched) GROUP BY k) AS l
              LEFT JOIN (SELECT intDiv(a_number, 1000) AS k, count() AS loaded, countIf(value IS NULL) AS big
                    FROM $t WHERE k IN (touched) GROUP BY k) AS r ON r.k = l.k"
    ch_query "DROP TABLE \`$DB\`.\`$s\`"
    ch_query "DROP TABLE \`$DB\`.\`$f\`"
}
