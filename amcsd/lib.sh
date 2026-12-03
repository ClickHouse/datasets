# American Mineralogist Crystal Structure Database (AMCSD), https://www.rruff.net/amcsd/
#
# One source file, one table. The AMCSD publishes its whole database as three zip archives of
# per-structure files, regenerated together:
#
#   https://www.rruff.net/AMS/zipped_files/cif.zip   ~65 MB, ~21,700 CIF files   -> amcsd_structures
#   https://www.rruff.net/AMS/zipped_files/amc.zip   ~13 MB, the same in AMCSD's own text format
#   https://www.rruff.net/AMS/zipped_files/dif.zip   ~40 MB, powder patterns computed from the CIFs
#
# cif.zip and dif.zip are loaded (dif.zip -> amcsd_powder_patterns, the computed X-ray powder
# patterns, the reference data for phase identification). amc.zip is not: it holds the same
# structures as the CIFs in a format nothing else reads.
#
# AMCSD_LOCAL_DIR=<dir> takes cif.zip and dif.zip from <dir> instead of the web: copies saved by
# hand from a browser that passed the check. That is how the 2026-12-03 load was made; the live
# URLs are still recorded as source_url, and source_time is when the copies were saved.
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
# A directory holding cif.zip and dif.zip saved by hand from a browser that passed the check.
AMCSD_LOCAL_DIR="${AMCSD_LOCAL_DIR:-}"
# The fewest rows a full archive can have: 21,720 in the 2026-10 capture, and the database only
# grows. A truncated or wrong file must not replace the table.
AMCSD_MIN_ROWS="${AMCSD_MIN_ROWS:-21000}"
# Smoke-test narrowing only: load just the first N files of the archive (and skip the minimum).
AMCSD_LIMIT="${AMCSD_LIMIT:-0}"

# amcsd_is_zip <file> <ext> - a complete, readable zip of .<ext> files (the CAPTCHA page is 4 kB of HTML).
# Counts rather than grep -q: an early exit kills unzip with SIGPIPE, and pipefail fails the test.
amcsd_is_zip() { unzip -tqq "$1" >/dev/null 2>&1 && [ "$(unzip -Z1 "$1" | grep -c "\\.$2\$")" -gt 0 ]; }

# amcsd_fetch <file> <dest> - gets cif.zip or dif.zip to <dest>; sets AMCSD_SOURCE_URL and
# AMCSD_SOURCE_TIME. Returns 1 (after a warning) only for dif.zip from the Internet Archive, which
# has no capture of it; every other failure stops the run.
amcsd_fetch() {
    local file="$1" dest="$2" url code hdr lm cdx ts orig
    url="$(dirname "$AMCSD_URL")/$file"
    rm -f "$dest"
    # A copy saved by hand from a browser that passed the site's check (see the top of this file).
    if [ -n "$AMCSD_LOCAL_DIR" ]; then
        [ -f "$AMCSD_LOCAL_DIR/$file" ] || die "AMCSD_LOCAL_DIR=$AMCSD_LOCAL_DIR has no $file"
        cp "$AMCSD_LOCAL_DIR/$file" "$dest"
        amcsd_is_zip "$dest" "${file%.zip}" \
            || die "$AMCSD_LOCAL_DIR/$file is not a readable zip of .${file%.zip} files (the CAPTCHA page saved by mistake?)"
        AMCSD_SOURCE_URL="$url"
        AMCSD_SOURCE_TIME="$(date -u -d "@$(stat -c %Y "$AMCSD_LOCAL_DIR/$file")" '+%F %T')"
        log "$file from $AMCSD_LOCAL_DIR ($(stat -c %s "$dest") bytes, saved $AMCSD_SOURCE_TIME UTC)"
        return 0
    fi
    hdr="$WORK_DIR/live.headers"
    rm -f "$hdr"
    code="$(curl -sS -L --max-time 1800 --retry 3 --retry-delay 10 -A "$AMCSD_UA" \
                 -D "$hdr" -o "$dest" -w '%{http_code}' "$url" 2>/dev/null)" || code="${code:-000}"
    if [ "$code" = 200 ] && amcsd_is_zip "$dest" "${file%.zip}"; then
        lm="$(sed -n -E 's/^[Ll]ast-[Mm]odified: *(.*)/\1/p' "$hdr" | tr -d '\r' | tail -n1)"
        AMCSD_SOURCE_URL="$url"
        AMCSD_SOURCE_TIME="$(date -u -d "${lm:-now}" '+%F %T')"
        log "$file from the live site ($(stat -c %s "$dest") bytes, Last-Modified ${lm:-unknown})"
        return 0
    fi
    if grep -qi 'Confirm you are human' "$dest" 2>/dev/null; then
        warn "the live $file answered HTTP $code with the RRUFF CAPTCHA page"
    else
        warn "the live $file answered HTTP $code and not a zip"
    fi
    rm -f "$dest"
    [ "$AMCSD_WAYBACK" = 1 ] \
        || die "the live $file is not available (rruff.net is behind a CAPTCHA; AMCSD_LOCAL_DIR loads a copy saved by hand); not loading"

    # The newest capture of either host's copy that the Internet Archive got a 200 for.
    cdx="$WORK_DIR/cdx.txt"
    : > "$cdx"
    for orig in "www.rruff.net/AMS/zipped_files/$file" "rruff.geo.arizona.edu/AMS/zipped_files/$file"; do
        curl -fsS --max-time 300 --retry 5 --retry-delay 30 --retry-all-errors -A "$AMCSD_UA" \
            "https://web.archive.org/cdx/search/cdx?url=$orig&filter=statuscode:200&output=txt&fl=timestamp,original" \
            >> "$cdx" || die "could not list the Internet Archive captures of $orig"
    done
    grep -E '^[0-9]{14} ' "$cdx" | sort -r > "$cdx.sorted" || true
    if [ ! -s "$cdx.sorted" ]; then
        [ "$file" != dif.zip ] || { warn "the Internet Archive has no capture of dif.zip"; return 1; }
        die "the Internet Archive has no capture of $file"
    fi
    while read -r ts orig; do
        log "trying the Internet Archive capture of $orig from $ts"
        curl -fsS -L --max-time 1800 --retry 5 --retry-delay 30 -A "$AMCSD_UA" -o "$dest" \
            "https://web.archive.org/web/${ts}id_/$orig" || { warn "capture $ts could not be downloaded"; continue; }
        if amcsd_is_zip "$dest" "${file%.zip}"; then
            AMCSD_SOURCE_URL="https://web.archive.org/web/${ts}id_/$orig"
            AMCSD_SOURCE_TIME="$(date -u -d "${ts:0:8} ${ts:8:2}:${ts:10:2}:${ts:12:2}" '+%F %T')"
            log "$file from the Internet Archive capture of $ts ($(stat -c %s "$dest") bytes)"
            return 0
        fi
        warn "capture $ts is not a readable zip; trying an older one"
    done < "$cdx.sorted"
    die "no usable copy of $file, live or archived"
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

# The SELECT for parse_dif.py's lines -> amcsd_powder_patterns.
amcsd_dif_select() {
    local f="$1"
    cat <<SQL
SELECT
    toUInt32(amcsd_id) AS amcsd_id, file_name, toDateTime(file_time, 'UTC') AS file_time, name,
    database_code, citation,
    toFloat64(a) AS a, toFloat64(b) AS b, toFloat64(c) AS c,
    toFloat64(alpha) AS alpha, toFloat64(beta) AS beta, toFloat64(gamma) AS gamma,
    trimBoth(space_group) AS space_group, toFloat64(wavelength) AS wavelength,
    toFloat64OrNull(cell_volume) AS cell_volume, toFloat64OrNull(density) AS density,
    toFloat64OrNull(max_abs_intensity) AS max_abs_intensity, toFloat64OrNull(rir) AS rir,
    arrayMap(x -> toFloat64(x), two_theta) AS two_theta,
    arrayMap(x -> toFloat64(x), intensity) AS intensity,
    arrayMap(x -> toFloat64(x), d_spacing) AS d_spacing,
    arrayMap(x -> toInt16(x), h) AS h, arrayMap(x -> toInt16(x), k) AS k, arrayMap(x -> toInt16(x), l) AS l,
    arrayMap(x -> toUInt16(x), multiplicity) AS multiplicity,
    dif,
    '$AMCSD_SOURCE_URL' AS source_url,
    toDateTime('$AMCSD_SOURCE_TIME', 'UTC') AS source_time
FROM file('$f', JSONEachRow, '
    amcsd_id String, file_name String, file_time String, name String, database_code String,
    citation String, a String, b String, c String, alpha String, beta String, gamma String,
    space_group String, wavelength String, cell_volume String, density String,
    max_abs_intensity String, rir String, two_theta Array(String), intensity Array(String),
    d_spacing Array(String), h Array(String), k Array(String), l Array(String),
    multiplicity Array(String), dif String')
SQL
}

# amcsd_load_patterns <dif.zip> - parses and replaces amcsd_powder_patterns whole.
amcsd_load_patterns() {
    local zip="$1" nd="$WORK_DIR/dif.ndjson" files rows n s
    files="$(unzip -Z1 "$zip" | grep -c '\.dif$')"
    python3 -I "$DATASET_DIR/parse_dif.py" "$zip" "$nd" 2> "$WORK_DIR/parse_dif.log" \
        || { cat "$WORK_DIR/parse_dif.log" >&2; die "parse_dif.py failed"; }
    rows="$(grep -oE '^parse: [0-9]+ rows' "$WORK_DIR/parse_dif.log" | awk '{print $2}')"
    [ "${rows:-0}" = "$files" ] || die "parsed ${rows:-0} patterns from $files .dif files in the zip"
    if [ "$AMCSD_LIMIT" -gt 0 ]; then
        head -n "$AMCSD_LIMIT" "$nd" > "$nd.limit" && mv "$nd.limit" "$nd"
        rows="$AMCSD_LIMIT"
    else
        [ "$rows" -ge "$AMCSD_MIN_ROWS" ] || die "only $rows files in dif.zip, fewer than AMCSD_MIN_ROWS=$AMCSD_MIN_ROWS; not replacing the table"
    fi
    s="$(create_staging amcsd_powder_patterns)"
    ch_insert_local "$s" "$(amcsd_dif_select "$nd")" || die "the insert into $s failed"
    n="$(table_rows "$s")"
    [ "$n" = "$rows" ] || die "staged $n patterns of $rows parsed"
    replace_from_staging amcsd_powder_patterns "$s"
    rm -f "$nd"
    log "amcsd_powder_patterns: $n patterns from $AMCSD_SOURCE_URL"
}

amcsd_run() {
    local zip="$WORK_DIR/cif.zip" dzip="$WORK_DIR/dif.zip" nd="$WORK_DIR/cif.ndjson" sha dsha="" files rows n s
    local cif_url cif_time
    amcsd_fetch cif.zip "$zip"
    cif_url="$AMCSD_SOURCE_URL" cif_time="$AMCSD_SOURCE_TIME"
    sha="$(sha256sum "$zip" | cut -c1-64)"
    # dif.zip after cif.zip; with AMCSD_WAYBACK it may not exist, and then only the structures load.
    if amcsd_fetch dif.zip "$dzip"; then
        dsha="$(sha256sum "$dzip" | cut -c1-64)"
        if [ "${AMCSD_MIRROR:-1}" = 1 ]; then
            r2_upload "$dzip" "$(r2_raw_prefix)dif-${AMCSD_SOURCE_TIME%% *}-${dsha:0:12}.zip" || warn "could not mirror dif.zip to R2"
        fi
        if [ "$ACTION" = update ] && [ "$dsha" = "$(state_get loaded_dif_sha256)" ] && [ "${AMCSD_FORCE:-0}" != 1 ]; then
            log "dif.zip is unchanged since the last load ($dsha)"
        else
            amcsd_load_patterns "$dzip"
            state_set loaded_dif_sha256 "$dsha"
        fi
        rm -f "$dzip"
    fi
    AMCSD_SOURCE_URL="$cif_url" AMCSD_SOURCE_TIME="$cif_time"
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
