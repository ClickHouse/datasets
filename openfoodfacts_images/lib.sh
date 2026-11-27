# Open Food Facts images: every uploaded product photo, its 400-pixel version and its OCR.
#
# Source: the public bucket `openfoodfacts-images` (AWS eu-west-3), anonymous over HTTPS. Its
# README documents the layout: data/<3>/<3>/<3>/<rest>/<imgid>.jpg (the original),
# <imgid>.400.jpg (resized) and <imgid>.json.gz (the Google Cloud Vision response). The barcode
# is zero-padded to 13 digits before it is split, so every key has the same depth.
# data/data_keys.gz lists every key and is regenerated at the bucket's monthly sync. Measured
# 2026-11-26: 30,233,931 keys, 10.08 M images; originals average 665 KiB (6.4 TiB), the 400-pixel
# versions 23 KiB (220 GiB), the OCR 12 KiB gzipped.
#
# Unit of work: a barcode prefix - the first three digits, or the first six where three would be
# more than OFFIMG_UNIT_MAX images (the '000' directory alone holds 636 k, because every short
# code is padded into it). The table is its own ledger, as in phenocam: a unit asks the table which
# (code, imgid) it already has and downloads the rest, so a run can be killed and rerun at any
# point and the monthly update is the same code path loading only what is new. Each insert has a
# query id derived from what it loads, its parts are dropped by name before it runs and if it
# fails, and its written_rows is checked against what was staged - see
# [[ledger-after-insert-duplicates]] in the project notes for why all three.
#
# Images deleted upstream stay here: the bucket keeps many of them too, and removing rows from a
# table on this disk means rewriting parts. Not handled yet; see the README.

OFFIMG_BASE="${OFFIMG_BASE:-https://openfoodfacts-images.s3.eu-west-3.amazonaws.com}"
OFFIMG_UA="${OFFIMG_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
OFFIMG_JOBS="${OFFIMG_JOBS:-6}"                 # units at once
OFFIMG_CONNECTIONS="${OFFIMG_CONNECTIONS:-24}"  # downloads at once, per unit
OFFIMG_UNIT_MAX="${OFFIMG_UNIT_MAX:-20000}"

offimg_curl() {
    curl -sS --fail --remove-on-error --retry 4 --retry-delay 5 --retry-connrefused --max-time 600 \
         --user-agent "$OFFIMG_UA" "$@"
}

# offimg_index - fetch data_keys.gz when it changed, and split it into one key file per unit.
#
# Writes $OFFIMG_RUN_DIR/units/<unit>.keys with lines "<code>\t<imgid>\t<file>", and
# $OFFIMG_RUN_DIR/units.txt with the unit names, largest first so the long ones start early.
offimg_index() {
    local dir="$OFFIMG_RUN_DIR" lm
    mkdir -p "$dir"
    lm="$(curl -fsSI --max-time 60 -A "$OFFIMG_UA" "$OFFIMG_BASE/data/data_keys.gz" \
          | tr -d '\r' | sed -n 's/^[Ll]ast-[Mm]odified: //p')"
    [ -n "$lm" ] || die "could not HEAD the bucket's key index"
    OFFIMG_INDEX_LM="$(date -u -d "$lm" +%s)"
    if [ ! -s "$dir/data_keys.gz" ] || [ "$(stat -c %Y "$dir/data_keys.gz")" != "$OFFIMG_INDEX_LM" ]; then
        log "downloading the key index ($lm)"
        offimg_curl -o "$dir/data_keys.gz.part" "$OFFIMG_BASE/data/data_keys.gz"
        touch -d "@$OFFIMG_INDEX_LM" "$dir/data_keys.gz.part"
        mv -f "$dir/data_keys.gz.part" "$dir/data_keys.gz"
    fi
    rm -rf "$dir/units"; mkdir -p "$dir/units"
    # One pass in clickhouse-local assigns each key its unit; awk then writes the per-unit files.
    # Only keys of the three documented forms are kept - the index lists itself, too.
    #
    # A unit is a range of codes, named "<lo>-<hi>": a code belongs to it when it is >= lo and
    # starts with something <= hi. A three-digit prefix small enough is one unit ("213-213").
    # A bigger one is cut into runs of consecutive nine-digit prefixes (the first three path
    # components) of about OFFIMG_UNIT_MAX images each ("000002071-000002388"). A unit per
    # six-digit prefix was 53,983 units, most of them a handful of images. Packing six-digit
    # prefixes was the first fix and was wrong: one six-digit prefix can be enormous - every
    # 8-digit barcode pads to 00000xxxxxxxx, and '000002' alone is 273 k images, 180 GB - and a
    # group takes a prefix whole when it starts below the limit, so units came out at 180 GB and
    # six of them in flight nearly filled the disk. The largest nine-digit prefix is 6.6 k images,
    # so a unit can overshoot OFFIMG_UNIT_MAX by at most that.
    ch_local --query "
        WITH splitByChar('/', key) AS p,
             extract(p[-1], '^([0-9]+)[.](400[.]jpg|jpg|json[.]gz)\$') AS imgid
        SELECT u.unit, k.code, k.imgid, k.file
        FROM (
            SELECT p[2] AS p3, p[2] || p[3] || p[4] AS p9, arrayStringConcat(arraySlice(p, 2, length(p) - 2)) AS code,
                   imgid, p[-1] AS file
            FROM file('$dir/data_keys.gz', LineAsString, 'key String')
            WHERE length(p) = 6 AND p[1] = 'data' AND imgid != ''
        ) AS k
        INNER JOIN (
            SELECT p3, p9,
                   if(sum(c) OVER (PARTITION BY p3) <= $OFFIMG_UNIT_MAX * 3,
                      p3 || '-' || p3,
                      min(p9) OVER w || '-' || max(p9) OVER w) AS unit
            FROM (
                SELECT p3, p9, c, intDiv(sum(c) OVER (PARTITION BY p3 ORDER BY p9) - c, $OFFIMG_UNIT_MAX * 3) AS g
                FROM (SELECT p[2] AS p3, p[2] || p[3] || p[4] AS p9, count() AS c
                      FROM file('$dir/data_keys.gz', LineAsString, 'key String')
                      WHERE length(p) = 6 AND p[1] = 'data' AND imgid != ''
                      GROUP BY p3, p9)
            )
            WINDOW w AS (PARTITION BY p3, g)
        ) AS u USING (p3, p9)
        ORDER BY u.unit, k.code, toUInt32(k.imgid), k.file
        FORMAT TSV" \
    | awk -F'\t' -v d="$dir/units" '
        # ($1 "") forces a string comparison. Unit names are digits, and awk compares two
        # numeric-looking strings as numbers: "000000" equals an unset variable (0), and "000"
        # equals "000000", which would merge units.
        ($1 "") != u { if (u != "") close(f); u = $1 ""; f = d "/" u ".keys" }
        { print $2 "\t" $3 "\t" $4 > f }'
    # find, not a glob on a command line: there are a few thousand unit files.
    find "$dir/units" -name '*.keys' -printf '%s\t%f\n' | sort -rn | cut -f2 | sed 's/[.]keys$//' > "$dir/units.txt"
    OFFIMG_INDEX_KEYS="$(find "$dir/units" -name '*.keys' -exec cat {} + | wc -l)"
}

# The product metadata for a unit's images, from openfoodfacts_products: uploader, upload time,
# dimensions and the roles each image is selected for. Both shapes of the `images` object occur -
# the 2025-26 one ({"uploaded": {"1": ...}, "selected": {"front": {"fr": {"imgid": ...}}}}) and
# the older flat one ({"1": ..., "front_fr": {"imgid": ...}}) - and imgid is sometimes a number,
# sometimes a string, hence trimming quotes off the raw value rather than JSONExtractString.
# offimg_range <sql expression> <unit "lo-hi"> -> a condition true for codes in the unit.
# Codes are digits, so everything starting with hi sorts below hi followed by byte 0xFF; and a
# plain range over the sort key is something the primary index can use, which LIKE on two
# prefixes is not.
offimg_range() {
    local lo="${2%-*}" hi="${2#*-}"
    printf "(%s >= '%s' AND %s < concat('%s', char(255)))" "$1" "$lo" "$1" "$hi"
}

offimg_meta_query() {
    local u="$1" pk
    # The products table is sorted by code, so this is a range read - except that short codes
    # are padded into '000…' in the bucket, which needs the length test as well.
    pk="$(offimg_range code "$u")"
    case "$u" in 000*) pk="($pk OR length(code) < 13)" ;; esac
    cat <<EOF
SELECT code13 AS code, toUInt32(kv.1) AS imgid, code AS product_code,
       JSONExtractString(kv.2, 'uploader') AS uploader,
       toUInt32(ifNull(JSONExtract(kv.2, 'uploaded_t', 'Nullable(Float64)'), 0)) AS uploaded_t,
       toUInt16(least(ifNull(JSONExtract(kv.2, 'sizes', 'full', 'w', 'Nullable(Float64)'), 0), 65535)) AS width,
       toUInt16(least(ifNull(JSONExtract(kv.2, 'sizes', 'full', 'h', 'Nullable(Float64)'), 0), 65535)) AS height,
       arrayMap(x -> x.1, arrayFilter(x -> x.2 = kv.1, sel)) AS selected
FROM (
    SELECT code, if(length(code) < 13, leftPad(code, 13, '0'), code) AS code13,
           JSONHas(doc, 'images', 'uploaded') AS new_shape,
           if(new_shape, JSONExtractKeysAndValuesRaw(doc, 'images', 'uploaded'),
                         arrayFilter(x -> match(x.1, '^[0-9]+\$'), JSONExtractKeysAndValuesRaw(doc, 'images'))) AS up,
           if(new_shape,
              arrayFlatten(arrayMap(r -> arrayMap(l -> (r.1 || '_' || l.1, trim(BOTH '"' FROM JSONExtractRaw(l.2, 'imgid'))),
                                                  JSONExtractKeysAndValuesRaw(r.2)),
                                    JSONExtractKeysAndValuesRaw(doc, 'images', 'selected'))),
              arrayMap(x -> (x.1, trim(BOTH '"' FROM JSONExtractRaw(x.2, 'imgid'))),
                       arrayFilter(x -> NOT match(x.1, '^[0-9]+\$'), JSONExtractKeysAndValuesRaw(doc, 'images')))) AS sel
    FROM \`$DB\`.openfoodfacts_products
    WHERE $pk AND id = code AND $(offimg_range code13 "$u")
)
ARRAY JOIN up AS kv
WHERE match(kv.1, '^[0-9]+\$')
-- Two products can pad to the same 13 digits ('00012345' and '0000000012345'); the bucket has one
-- directory for both. Keep one metadata row per image, preferring the code that is already 13
-- digits, or the join below would load each such image twice.
ORDER BY code, imgid, length(product_code) DESC
LIMIT 1 BY code, imgid
FORMAT Native
EOF
}

# The rows of one unit, built in clickhouse-local from the downloaded files and the metadata.
offimg_rows_query() {
    local dir="$1"
    cat <<EOF
SELECT
    f.code AS code,
    f.imgid AS imgid,
    m.product_code AS product_code,
    m.uploader AS uploader,
    toDateTime(m.uploaded_t) AS uploaded,
    m.width AS width,
    m.height AS height,
    m.selected AS selected,
    toUInt32(length(f.raw)) AS bytes,
    f.raw AS image,
    toUInt32(length(f.small)) AS thumbnail_bytes,
    f.small AS thumbnail,
    toDateTime(toUInt32(ifNull(JSONExtract(f.vision, 'created_at', 'Nullable(Float64)'), 0))) AS ocr_created,
    JSONExtractString(f.vision, 'responses', 1, 'fullTextAnnotation', 'text') AS ocr_text,
    arrayMap(x -> JSONExtractString(x, 'description'),
             JSONExtractArrayRaw(f.vision, 'responses', 1, 'labelAnnotations')) AS ocr_labels,
    f.vision AS ocr
FROM (
    -- Joins, not a GROUP BY over the three files: aggregating the blobs held a whole unit in
    -- memory several times over (37 GiB and failed on 20 k images). Here the originals - 97% of
    -- the bytes - stream through on the left, and only the 400-pixel versions and the OCR are
    -- held in the hash table. FULL, because a few hundred images have no original in the bucket.
    SELECT code, imgid, r.raw AS raw, s.small AS small, s.vision AS vision
    FROM (
        SELECT splitByChar('/', _path)[-2] AS code, toUInt32(extract(_file, '^([0-9]+)')) AS imgid,
               raw_blob AS raw
        FROM file('$dir/files/*/*.jpg', RawBLOB)
        WHERE match(_file, '^[0-9]+[.]jpg\$')
    ) AS r
    FULL OUTER JOIN (
        SELECT code, imgid, t.small AS small, o.vision AS vision
        FROM (
            SELECT splitByChar('/', _path)[-2] AS code, toUInt32(extract(_file, '^([0-9]+)')) AS imgid,
                   raw_blob AS small
            FROM file('$dir/files/*/*.400.jpg', RawBLOB)
        ) AS t
        FULL OUTER JOIN (
            SELECT splitByChar('/', _path)[-2] AS code, toUInt32(extract(_file, '^([0-9]+)')) AS imgid,
                   raw_blob AS vision
            FROM file('$dir/files/*/*.json.gz', RawBLOB)
        ) AS o USING (code, imgid)
    ) AS s USING (code, imgid)
) AS f
LEFT JOIN file('$dir/meta.native', Native) AS m ON m.code = f.code AND m.imgid = f.imgid
SETTINGS join_use_nulls = 0, max_threads = 4, query_plan_join_swap_table = 'false'
EOF
}

# offimg_load_unit <unit> - load whatever the index lists for this prefix that the table lacks.
offimg_load_unit() {
    local u="$1" work="$OFFIMG_RUN_DIR" dir qid wanted files got rows staged
    dir="$work/work/$u"
    [ ! -e "$work/blocked" ] || return 1
    rm -rf "$dir"; mkdir -p "$dir/files"

    # A unit is up to ~15 GB on local disk until it is inserted, and this machine runs other
    # backfills. Wait for room rather than fail: a failure here would be instant for every unit
    # left in the queue, and the run would end having marked them all failed.
    local free waited=0
    while free="$(df --output=avail -BG "$dir" | tail -1 | tr -dc 0-9)"; [ "$free" -lt "${OFFIMG_MIN_FREE_GB:-150}" ]; do
        [ "$waited" -gt 0 ] || warn "$u: only ${free} GB free on the work disk; waiting for ${OFFIMG_MIN_FREE_GB:-150}"
        [ "$waited" -lt 21600 ] || { warn "$u: waited six hours for disk space; giving up on this unit"; rm -rf "$dir"; return 1; }
        sleep 60; waited=$((waited + 60))
    done

    # 1. what the table has for this prefix, and so what is wanted
    ch_query "SELECT code, imgid FROM \`$DB\`.openfoodfacts_images WHERE $(offimg_range code "$u") FORMAT TSV" \
        | sort -u > "$dir/have"
    awk -F'\t' 'FILENAME == ARGV[1] { have[$1 "\t" $2] = 1; next }
                !(($1 "\t" $2) in have)' "$dir/have" "$work/units/$u.keys" > "$dir/wanted"
    files="$(wc -l < "$dir/wanted")"
    wanted="$(cut -f1,2 "$dir/wanted" | sort -u | wc -l)"
    if [ "$wanted" = 0 ]; then rm -rf "$dir"; return 0; fi

    # 2. the files: <code>/<file> under files/, the bucket path rebuilt from the code
    awk -F'\t' -v base="$OFFIMG_BASE" -v out="$dir/files" '
        { c = $1; p = substr(c, 1, 3) "/" substr(c, 4, 3) "/" substr(c, 7, 3) "/" substr(c, 10)
          printf "url = \"%s/data/%s/%s\"\noutput = \"%s/%s/%s\"\n", base, p, $3, out, c, $3 }' \
        "$dir/wanted" > "$dir/files.cfg"
    offimg_curl --create-dirs --parallel --parallel-max "$OFFIMG_CONNECTIONS" -K "$dir/files.cfg" \
        2>"$dir/files.err" || true
    got="$(find "$dir/files" -type f | wc -l)"
    if [ "$got" -lt "$files" ]; then
        # A few 404s are the index running ahead of a deletion. Most of a unit refused is the
        # bucket saying no, and continuing would turn that into a silently partial dataset.
        if [ $((got * 2)) -lt "$files" ] && grep -qE 'error: (403|429|503)' "$dir/files.err"; then
            warn "$u: $got of $files files downloaded and the bucket is refusing; stopping"
            touch "$work/blocked"; rm -rf "$dir"; return 1
        fi
        # A 404 is a file the index lists and the bucket has since deleted: final, not a failure
        # to retry. Without this, a unit whose remaining files are all deleted ones failed on
        # every run (46 such units on 2026-11-27), so no run could ever finish with zero failed
        # units and the index was never recorded as loaded. Anything else missing - timeouts,
        # resets, 5xx - is still a failure, and the unit is retried by the next run.
        local gone
        gone="$(grep -c 'error: 404' "$dir/files.err" || true)"
        if [ $((got + gone)) -lt "$files" ] && [ $((got * 100)) -lt $((files * 99)) ]; then
            warn "$u: only $got of $files files downloaded: $(grep -o 'error: [0-9]*' "$dir/files.err" | sort | uniq -c | tr '\n' ' ')"
            rm -rf "$dir"; return 1
        fi
        [ "$gone" = 0 ] || log "$u: $gone file(s) listed in the index are gone from the bucket"
        if [ "$got" = 0 ]; then rm -rf "$dir"; return 0; fi
    fi

    # 3. metadata from the products table
    ch --query "$(offimg_meta_query "$u")" > "$dir/meta.native" \
        || { warn "$u: could not read the products' image metadata"; rm -rf "$dir"; return 1; }

    # 4. one insert, removable by name
    staged="$(find "$dir/files" -type f | sed -E 's|.*/([^/]+)/([0-9]+)\.[^/]*$|\1 \2|' | sort -u | wc -l)"
    qid="offimg-$u-$(md5sum "$dir/wanted" | cut -c1-12)"
    drop_parts_of openfoodfacts_images "$qid"
    # One insert thread and big blocks: a unit should become a few parts, not hundreds.
    local -a CH_INSERT_ARGS=(--max_insert_threads 1 --min_insert_block_size_rows 0
                    --min_insert_block_size_bytes 1073741824 --max_memory_usage 30000000000)
    if ! INSERT_QUERY_ID="$qid" ch_insert_local openfoodfacts_images "$(offimg_rows_query "$dir")" \
             --max_memory_usage 40000000000 2>"$dir/insert.err"; then
        warn "$u: the insert failed: $(head -c 400 "$dir/insert.err")"
        drop_parts_of openfoodfacts_images "$qid"; rm -rf "$dir"; return 1
    fi
    rows="$(inserted_rows "$qid")"
    if [ "$rows" != "$staged" ]; then
        warn "$u: staged $staged images and the server wrote $rows; undoing"
        drop_parts_of openfoodfacts_images "$qid"; rm -rf "$dir"; return 1
    fi
    log "$u: $rows images loaded ($(du -sh "$dir/files" | cut -f1))"
    rm -rf "$dir"
}

# offimg_run - one pass over the whole index.
offimg_run() {
    export OFFIMG_RUN_DIR="$WORK_DIR"
    rm -f "$WORK_DIR/blocked"
    offimg_index
    local n images failed
    n="$(wc -l < "$WORK_DIR/units.txt")"
    images="$(find "$WORK_DIR/units" -name "*.keys" -exec cut -f1,2 {} + | sort -u | wc -l)"
    log "index: $(printf "%'d" "$OFFIMG_INDEX_KEYS") keys, $(printf "%'d" "$images") images in $n units"
    if [ -n "${OFFIMG_ONLY:-}" ]; then          # smoke tests only: the units holding these code prefixes
        awk -v only="$OFFIMG_ONLY" 'BEGIN { n = split(only, x, ",") }
            { split($0, r, "-")
              for (i = 1; i <= n; i++)
                  if ((x[i] "") >= (r[1] "") && (substr(x[i], 1, length(r[2])) "") <= (r[2] "")) { print; break } }' \
            "$WORK_DIR/units.txt" > "$WORK_DIR/units.only"
        mv "$WORK_DIR/units.only" "$WORK_DIR/units.txt"; n="$(wc -l < "$WORK_DIR/units.txt")"
        log "OFFIMG_ONLY: $n unit(s): $(tr '\n' ' ' < "$WORK_DIR/units.txt")"
    fi
    : > "$WORK_DIR/failed.txt"
    # A unit that fails says so in the log and is picked up by the next run, which finds it
    # still missing from the table; failed.txt only counts them for the index row.
    DATASETS_NO_LOCK=1 xargs -P "$OFFIMG_JOBS" -I{} sh -c \
        '"$1" --unit "$2" || echo "$2" >> "$3"' _ "$DATASET_DIR/populate/run.sh" {} "$WORK_DIR/failed.txt" \
        < "$WORK_DIR/units.txt" || true
    [ ! -e "$WORK_DIR/blocked" ] || die "the bucket refused requests; stopped (see the warnings above)"
    failed="$(wc -l < "$WORK_DIR/failed.txt")"
    # A smoke test ran a few units, not the index: recording it would tell the update - and the
    # monitor - that the whole index is loaded. (The first smoke test did exactly that.)
    if [ -n "${OFFIMG_ONLY:-}" ]; then
        log "done (OFFIMG_ONLY, not recorded): $(printf "%'d" "$(table_rows openfoodfacts_images)") images in the table; $failed unit(s) failed"
        return 0
    fi
    ch_query "INSERT INTO \`$DB\`.openfoodfacts_images_index VALUES
              ($OFFIMG_INDEX_LM, $OFFIMG_INDEX_KEYS, $images, $n, $failed, now())"
    log "done: $(printf "%'d" "$(table_rows openfoodfacts_images)") images in the table; $failed unit(s) failed"
}
