# American Mineralogist Crystal Structure Database (AMCSD), https://www.rruff.net/amcsd/
#
# One source file, one table. The AMCSD publishes its whole database as three zip archives of
# per-structure files, regenerated together:
#
#   https://www.rruff.net/AMS/zipped_files/cif.zip   ~65 MB, ~21,700 CIF files   -> amcsd_structures
#   https://www.rruff.net/AMS/zipped_files/amc.zip   ~13 MB, the same in AMCSD's own text format
#   https://www.rruff.net/AMS/zipped_files/dif.zip   ~40 MB, powder patterns computed from the CIFs
#
# Only cif.zip is loaded: amc.zip holds the same structures in a format nothing else reads, and
# dif.zip is derived from the CIFs (and has no Internet Archive capture, see below).
#
# THE LIVE ARCHIVE IS BEHIND A CAPTCHA. The RRUFF project (University of Arizona) moved from
# rruff.info / rruff.geo.arizona.edu to rruff.net in 2025 and, by October 2026, put the whole of
# rruff.net - the zip files included - behind a reCAPTCHA page ("Automated traffic has been
# overwhelming this site, so visitors are asked to confirm they're human"), answering HTTP 403 to
# every request without the cookie. The old hosts no longer accept connections. We do not get
# around a CAPTCHA, so while the gate is up this loader stops with a clear error. If the RRUFF team
# allow-lists this collection (support@rruff.net), the live path starts working with no change here.
#
# AMCSD_WAYBACK=1 (off by default; the user's call, not the loader's) takes the newest Internet
# Archive capture of the same file instead - the Wayback Machine holds cif.zip as of 2026-10-21,
# 21,720 files - and records which one it used in source_url / source_time.
#
# A complete replacement on each load, through staging, so a reader never sees half of it; the
# parse count and the staged count are both checked against the zip's own listing first.

AMCSD_UA="${AMCSD_UA:-ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)}"
AMCSD_URL="${AMCSD_URL:-https://www.rruff.net/AMS/zipped_files/cif.zip}"
AMCSD_WAYBACK="${AMCSD_WAYBACK:-0}"
# The fewest rows a full archive can have: 21,720 in the 2026-10 capture, and the database only
# grows. A truncated or wrong file must not replace the table.
AMCSD_MIN_ROWS="${AMCSD_MIN_ROWS:-21000}"
# Smoke-test narrowing only: load just the first N files of the archive (and skip the minimum).
AMCSD_LIMIT="${AMCSD_LIMIT:-0}"

# amcsd_is_zip <file> - a complete, readable zip of CIF files (the CAPTCHA page is 1.5 kB of HTML).
amcsd_is_zip() { unzip -tqq "$1" >/dev/null 2>&1 && unzip -Z1 "$1" | grep -q '\.cif$'; }

# amcsd_fetch <dest> - downloads cif.zip to <dest>; sets AMCSD_SOURCE_URL and AMCSD_SOURCE_TIME.
amcsd_fetch() {
    local dest="$1" code hdr lm cdx ts orig
    hdr="$WORK_DIR/live.headers"
    rm -f "$dest" "$hdr"
    code="$(curl -sS -L --max-time 1800 --retry 3 --retry-delay 10 -A "$AMCSD_UA" \
                 -D "$hdr" -o "$dest" -w '%{http_code}' "$AMCSD_URL" 2>/dev/null)" || code="${code:-000}"
    if [ "$code" = 200 ] && amcsd_is_zip "$dest"; then
        lm="$(sed -n -E 's/^[Ll]ast-[Mm]odified: *(.*)/\1/p' "$hdr" | tr -d '\r' | tail -n1)"
        AMCSD_SOURCE_URL="$AMCSD_URL"
        AMCSD_SOURCE_TIME="$(date -u -d "${lm:-now}" '+%F %T')"
        log "cif.zip from the live site ($(stat -c %s "$dest") bytes, Last-Modified ${lm:-unknown})"
        return 0
    fi
    if grep -qi 'Confirm you are human' "$dest" 2>/dev/null; then
        warn "the live archive answered HTTP $code with the RRUFF CAPTCHA page"
    else
        warn "the live archive answered HTTP $code and not a zip"
    fi
    rm -f "$dest"
    [ "$AMCSD_WAYBACK" = 1 ] || die "the live cif.zip is not available (see lib.sh: rruff.net is behind a CAPTCHA); not loading"

    # The newest capture of either host's copy that the Internet Archive got a 200 for. CDX lists
    # them oldest first; collapse on the digest keeps one per distinct file.
    cdx="$WORK_DIR/cdx.txt"
    : > "$cdx"
    for orig in "www.rruff.net/AMS/zipped_files/cif.zip" "rruff.geo.arizona.edu/AMS/zipped_files/cif.zip"; do
        curl -fsS --max-time 300 --retry 5 --retry-delay 30 --retry-all-errors -A "$AMCSD_UA" \
            "https://web.archive.org/cdx/search/cdx?url=$orig&filter=statuscode:200&output=txt&fl=timestamp,original" \
            >> "$cdx" || die "could not list the Internet Archive captures of $orig"
    done
    grep -E '^[0-9]{14} ' "$cdx" | sort -r > "$cdx.sorted" || true
    [ -s "$cdx.sorted" ] || die "the Internet Archive has no capture of cif.zip"
    while read -r ts orig; do
        log "trying the Internet Archive capture of $orig from $ts"
        curl -fsS -L --max-time 1800 --retry 5 --retry-delay 30 -A "$AMCSD_UA" -o "$dest" \
            "https://web.archive.org/web/${ts}id_/$orig" || { warn "capture $ts could not be downloaded"; continue; }
        if amcsd_is_zip "$dest"; then
            AMCSD_SOURCE_URL="https://web.archive.org/web/${ts}id_/$orig"
            AMCSD_SOURCE_TIME="$(date -u -d "${ts:0:8} ${ts:8:2}:${ts:10:2}:${ts:12:2}" '+%F %T')"
            log "cif.zip from the Internet Archive capture of $ts ($(stat -c %s "$dest") bytes)"
            return 0
        fi
        warn "capture $ts is not a readable zip; trying an older one"
    done < "$cdx.sorted"
    die "no usable copy of cif.zip, live or archived"
}

# The SELECT that turns parse.py's lines into table rows. Every field arrives as a string.
amcsd_num() { printf "toFloat64OrNull(replaceRegexpAll(%s, '\\\\([0-9]*\\\\)', ''))" "$1"; }
amcsd_select() {
    local f="$1"
    cat <<SQL
SELECT
    toUInt32(amcsd_id) AS amcsd_id,
    kind,
    file_name,
    toDateTime(file_time, 'UTC') AS file_time,
    name,
    database_code,
    mineral,
    formula_title,
    formula_sum,
    arraySort(arrayDistinct(extractAll(formula_sum, '[A-Z][a-z]?'))) AS elements,
    authors,
    journal,
    volume,
    toUInt16OrNull(year) AS year,
    page_first,
    page_last,
    title,
    locality,
    $(amcsd_num a) AS a,
    $(amcsd_num b) AS b,
    $(amcsd_num c) AS c,
    $(amcsd_num alpha) AS alpha,
    $(amcsd_num beta) AS beta,
    $(amcsd_num gamma) AS gamma,
    $(amcsd_num cell_volume) AS cell_volume,
    $(amcsd_num density) AS density,
    trimBoth(space_group) AS space_group,
    multiIf(
        length(sg_ops) = 0, '',
        length(sg_ops) >= 2 AND match(sg_ops[2], '^-?3'), 'cubic',
        match(sg_ops[1], '^-?4'), 'tetragonal',
        match(sg_ops[1], '^-?6'), 'hexagonal',
        match(sg_ops[1], '^-?3'), 'trigonal',
        arrayAll(x -> match(x, '^-?1\$'), sg_ops), 'triclinic',
        length(sg_ops) = 1 OR arrayCount(x -> NOT match(x, '^-?1\$'), sg_ops) = 1, 'monoclinic',
        'orthorhombic') AS crystal_system,
    symops,
    atom_label,
    arrayMap(x -> $(amcsd_num x), atom_x) AS atom_x,
    arrayMap(x -> $(amcsd_num x), atom_y) AS atom_y,
    arrayMap(x -> $(amcsd_num x), atom_z) AS atom_z,
    arrayMap(x -> $(amcsd_num x), atom_occupancy) AS atom_occupancy,
    arrayMap(x -> $(amcsd_num x), atom_u_iso) AS atom_u_iso,
    cif,
    '$AMCSD_SOURCE_URL' AS source_url,
    toDateTime('$AMCSD_SOURCE_TIME', 'UTC') AS source_time
FROM
(
    SELECT *, arraySlice(arrayFilter(x -> x != '', splitByChar(' ', trimBoth(space_group))), 2) AS sg_ops
    FROM file('$f', JSONEachRow, '
        amcsd_id String, kind String, file_name String, file_time String, name String,
        database_code String, mineral String, formula_title String, formula_sum String,
        authors Array(String), journal String, volume String, year String, page_first String,
        page_last String, title String, locality String, a String, b String, c String,
        alpha String, beta String, gamma String, cell_volume String, density String,
        space_group String, symops Array(String), atom_label Array(String), atom_x Array(String),
        atom_y Array(String), atom_z Array(String), atom_occupancy Array(String),
        atom_u_iso Array(String), cif String')
)
SQL
}

amcsd_run() {
    local zip="$WORK_DIR/cif.zip" nd="$WORK_DIR/cif.ndjson" sha files rows n s
    amcsd_fetch "$zip"
    sha="$(sha256sum "$zip" | cut -c1-64)"
    if [ "$ACTION" = update ] && [ "$sha" = "$(state_get loaded_sha256)" ] && [ "${AMCSD_FORCE:-0}" != 1 ]; then
        log "cif.zip is unchanged since the last load ($sha); nothing to do"
        return 0
    fi
    # Best effort: a copy of exactly what was loaded, since the origin is hard to reach.
    # AMCSD_MIRROR=0 skips it (smoke tests in a scratch database).
    if [ "${AMCSD_MIRROR:-1}" = 1 ]; then
        r2_upload "$zip" "$(r2_raw_prefix)cif-${AMCSD_SOURCE_TIME%% *}-${sha:0:12}.zip" || warn "could not mirror cif.zip to R2"
    fi

    files="$(unzip -Z1 "$zip" | grep -c '\.cif$')"
    python3 -I "$DATASET_DIR/parse.py" "$zip" "$nd" 2> "$WORK_DIR/parse.log" || { cat "$WORK_DIR/parse.log" >&2; die "parse.py failed"; }
    cat "$WORK_DIR/parse.log" >&2
    rows="$(grep -oE '^parse: [0-9]+ rows' "$WORK_DIR/parse.log" | awk '{print $2}')"
    [ "${rows:-0}" = "$files" ] || die "parsed ${rows:-0} rows from $files CIF files in the zip"
    if [ "$AMCSD_LIMIT" -gt 0 ]; then
        head -n "$AMCSD_LIMIT" "$nd" > "$nd.limit" && mv "$nd.limit" "$nd"
        rows="$AMCSD_LIMIT"
        warn "AMCSD_LIMIT=$AMCSD_LIMIT: loading only the first $rows files (smoke test)"
    else
        [ "$rows" -ge "$AMCSD_MIN_ROWS" ] || die "only $rows files in cif.zip, fewer than AMCSD_MIN_ROWS=$AMCSD_MIN_ROWS; not replacing the table"
    fi

    s="$(create_staging amcsd_structures)"
    ch_insert_local "$s" "$(amcsd_select "$nd")" || die "the insert into $s failed"
    n="$(table_rows "$s")"
    [ "$n" = "$rows" ] || die "staged $n rows of $rows parsed"
    replace_from_staging amcsd_structures "$s"
    state_set loaded_sha256 "$sha"
    state_set loaded_source "$AMCSD_SOURCE_URL"
    rm -f "$nd"
    log "done: $n CIF files from $AMCSD_SOURCE_URL"
}
