# Microsoft Global ML Building Footprints.
# https://github.com/microsoft/GlobalMLBuildingFootprints  -  ODbL.
#
# About 1.4 billion building outlines, machine-extracted from imagery, published as 30,344
# gzipped files - one per (region, Bing quadkey) - and indexed by a single dataset-links.csv.
# 117 GB compressed in total, no credentials and no rate limit.
#
# A file is the unit of work, because the whole set is far too large to be all-or-nothing and
# because the index already divides it into pieces that are independently meaningful. Each file
# is fetched, parsed, inserted and recorded in microsoft_buildings_files; a failed file undoes
# its own parts by name and is retried on the next run.
#
# The files are named .csv.gz and are not CSV. Every line is a GeoJSON Feature. Reading them as
# CSV appears to work - a line with no comma is one field - and produces a table of JSON text,
# which is why the parse below is explicit about it.
#
# The index is the only list, and it is dated. dataset-links.csv points at a release directory
# and Microsoft reissues the whole collection rather than patching it, so the release is recorded
# per file and the loader refuses to mix two.
#
# THERE IS NO STABLE URL FOR THE LATEST RELEASE. Microsoft has moved the hosting twice - to
# minedbuildings.z5.web on 2024-11-07 and to bfppub.blob on 2026-07-24 - and each time the old
# index stayed where it was, frozen. This loader polled the frozen one and reported "every file
# is already loaded" every week from July to November 2026 while three releases went by. On the
# new host each release has its own dated index and nothing undated points at the newest (every
# guess at one is a 404), so the README's changelog is the only announcement. The index URL is
# read out of it, and the run fails if the changelog names a release newer than any index it
# links to - which is what the next move of the hosting will look like.
#
#   MSB_INDEX=<url>    use this index instead of discovering one
MSB_INDEX="${MSB_INDEX:-}"
MSB_README="${MSB_README:-https://raw.githubusercontent.com/microsoft/GlobalMLBuildingFootprints/main/README.md}"
# Where the files of a run go. The live tables unless a new release is being built beside them;
# see msb_run. Exported, because the per-file workers are separate processes.
MSB_TABLE="${MSB_TABLE:-microsoft_buildings}"
MSB_FILES="${MSB_FILES:-microsoft_buildings_files}"
export MSB_TABLE MSB_FILES

# One file at a time by default. This is a public Azure static website with no published rate
# limit, but the files are large and the parse is the bottleneck, not the fetch.
MSB_JOBS="${MSB_JOBS:-2}"

# msb_index_url - the index of the newest release, from the README's changelog.
msb_index_url() {
    if [ -n "$MSB_INDEX" ]; then echo "$MSB_INDEX"; return; fi
    local readme url linked announced
    readme="$(curl -fsSL --max-time 60 --retry 3 "$MSB_README")" \
        || die "could not fetch $MSB_README, which is the only place a new release is announced"
    # The dated directories sort as text, and every candidate shares the prefix before them.
    url="$(grep -oE 'https://bfppub\.blob\.core\.windows\.net/%24web/[0-9]{4}-[0-9]{2}-[0-9]{2}/dataset-links\.csv' <<<"$readme" \
           | sort -u | tail -1)"
    [ -n "$url" ] || die "the README links to no bfppub dataset-links.csv; the hosting has moved again - find the new index and set MSB_INDEX"
    linked="$(msb_release "$url")"
    # Changelog entries are "* 2026-11-12 - Added ...".
    announced="$(grep -oE '^\* *[0-9]{4}-[0-9]{2}-[0-9]{2} +-' <<<"$readme" | grep -oE '[0-9]{4}-[0-9]{2}-[0-9]{2}' | sort | tail -1)"
    if [ -n "$announced" ] && [[ "$announced" > "$linked" ]]; then
        die "the README announces release $announced but the newest index it links to on bfppub is $linked.
  The hosting has probably moved again. Find the new dataset-links.csv in the README and run with
  MSB_INDEX=<its url>, then teach msb_index_url the new host."
    fi
    echo "$url"
}

# msb_index <dest> - fetch the index of files, once per run.
msb_index() {
    local dest="$1" url
    if [ ! -s "$dest" ]; then
        url="$(msb_index_url)" || exit 1
        log "index: $url"
        fetch "$url" "$dest"
    fi
    [ -s "$dest" ] || die "could not fetch the file index"
    local head
    head="$(head -1 "$dest" | tr -d '\r')"
    [ "$head" = "Location,QuadKey,Url,Size,UploadDate" ] \
        || die "the index header changed: '$head' - every column below is positional"
    echo "$dest"
}

# msb_release <url> - the dated release directory out of an index or file URL.
#
# Both layouts put the date right before the data: .../global-buildings/2026-02-03/global-buildings.geojsonl/...
# on the old host and .../2026-11-12/global-buildings.geojsonl/... on the new. The first version of
# this anchored on "/global-buildings/<date>/", which the new host does not have, and would have
# failed every file of a new release with "cannot read a release date".
msb_release() {
    sed -nE 's|.*/([0-9]{4}-[0-9]{2}-[0-9]{2})/(global-buildings\.geojsonl/.*\|dataset-links\.csv)$|\1|p' <<<"$1"
}

# msb_loaded_release [<ledger>] - the release already in a ledger (the live one by default), or empty.
msb_loaded_release() {
    ch_query "SELECT any(\`release\`) FROM \`$DB\`.\`${1:-microsoft_buildings_files}\` FINAL"
}

# msb_select <file> <country> <quadkey>
#
# Read line by line as text and pulled apart with JSONExtract, rather than handed to JSONEachRow.
# The geometry is a nested array of coordinate pairs and the properties carry sentinels, so the
# conversion wants to be visible here rather than inferred.
#
# AREA: the Cartesian area of the ring in square degrees, scaled by the length of a degree of
# longitude at this latitude. Equirectangular, which at the size of a building is accurate to
# far better than the tracing error.
#
# Height and confidence: unknown is NULL, so that an average is an average of the buildings that
# have one. The source spelled unknown -1 up to 2026-08-13 and JSON null from 2026-11-12, and both
# are read here. JSONExtractFloat cannot be used for this: it returns 0 for a null, so on the new
# release every unmeasured building - nineteen in twenty - would have become a height of 0 m.
msb_select() {
    local f="$1" country="$2" quadkey="$3"
    cat <<SQL
WITH
    JSONExtract(line, 'geometry', 'Tuple(type String, coordinates Array(Array(Tuple(Float64, Float64))))') AS geom,
    geom.2 AS rings,
    rings[1] AS ring
SELECT
    '$(printf '%s' "$country" | sed "s/'/\\\\'/g")' AS country,
    '$quadkey' AS quadkey,
    ring::Ring AS footprint,
    (arrayMin(arrayMap(p -> p.2, ring)) + arrayMax(arrayMap(p -> p.2, ring))) / 2 AS lat,
    (arrayMin(arrayMap(p -> p.1, ring)) + arrayMax(arrayMap(p -> p.1, ring))) / 2 AS lon,
    toFloat32(abs(polygonAreaCartesian([ring])) * pow(111320.0, 2) * cos(lat * pi() / 180)) AS area_m2,
    JSONExtract(line, 'properties', 'height', 'Nullable(Float64)') AS height_raw,
    JSONExtract(line, 'properties', 'confidence', 'Nullable(Float64)') AS confidence_raw,
    if(height_raw <= -1, NULL, toFloat32(height_raw)) AS height,
    if(confidence_raw <= -1, NULL, toFloat32(confidence_raw)) AS confidence
FROM file('$f', LineAsString)
WHERE line != '' AND length(rings) = 1 AND length(ring) >= 4
SQL
}

# msb_load_file <country> <quadkey> <url>
msb_load_file() {
    local country="$1" quadkey="$2" url="$3"
    local gz dir plain qid rows source_rows bytes multi release
    release="$(msb_release "$url")"
    [ -n "$release" ] || { warn "$country/$quadkey: cannot read a release date out of the URL"; return 1; }

    dir="$WORK_DIR/f-$country-$quadkey"
    rm -rf "$dir"; mkdir -p "$dir"
    gz="$dir/part.csv.gz"; plain="$dir/part.jsonl"

    if ! fetch "$url" "$gz" 2>/dev/null || [ ! -s "$gz" ]; then
        warn "$country/$quadkey: download failed"; rm -rf "$dir"; return 1
    fi
    bytes="$(stat -c%s "$gz")"
    if ! gunzip -c "$gz" > "$plain" 2>/dev/null; then
        warn "$country/$quadkey: not a readable gzip ($bytes bytes)"; rm -rf "$dir"; return 1
    fi
    rm -f "$gz"
    source_rows="$(grep -c . "$plain" || true)"
    if [ "${source_rows:-0}" = 0 ]; then
        warn "$country/$quadkey: the file is empty"; rm -rf "$dir"; return 1
    fi

    # A footprint with a hole would be silently truncated to its outer ring by the SELECT, so it
    # is counted first and the file is refused if there are any. See microsoft_buildings.sql.
    multi="$(grep -c '"coordinates": \[\[\[.*\]\], *\[\[' "$plain" 2>/dev/null || true)"
    multi="${multi:-0}"
    if [ "$multi" != 0 ]; then
        warn "$country/$quadkey: $multi feature(s) have more than one ring, which this schema cannot hold"
        rm -rf "$dir"; return 1
    fi

    qid="msb-$country-$quadkey-$(date -u +%s)"
    if ! INSERT_QUERY_ID="$qid" ch_insert_local "$MSB_TABLE" \
            "$(msb_select "$plain" "$country" "$quadkey")" --max_memory_usage 20000000000; then
        warn "$country/$quadkey: the insert failed"
        drop_parts_of "$MSB_TABLE" "$qid"; rm -rf "$dir"; return 1
    fi
    rows="$(inserted_rows "$qid")"
    rm -rf "$dir"

    # Every line is one building and none are dropped: the WHERE only excludes blanks and
    # malformed rings, and a file containing either is a file worth failing on.
    if [ "${rows:-0}" != "$source_rows" ]; then
        warn "$country/$quadkey: the file holds $source_rows buildings but $rows were inserted; undoing"
        drop_parts_of "$MSB_TABLE" "$qid"
        return 1
    fi

    ch_query "INSERT INTO \`$DB\`.\`$MSB_FILES\`
              (country, quadkey, \`release\`, url, bytes, source_rows, rows_loaded, multi_ring, loaded_at)
              VALUES ('$country', '$quadkey', '$release', '$url', $bytes, $source_rows, $rows, 0, now())" >/dev/null
    log "$country/$quadkey: $(printf "%'d" "$rows") buildings"
}

# ---------------------------------------------------------------------------------------------
# A NEW RELEASE IS BUILT BESIDE THE OLD ONE, THEN SWAPPED IN.
#
# Microsoft reissues the whole collection, so moving to a new release is a full reload: about a
# day, 1.4 billion rows. Truncating first would leave the table empty, or half-full, for all of
# that day, and the published snapshot with it. Instead the new release goes into
# microsoft_buildings_next and microsoft_buildings_files_next, which survive between runs so that
# a failure a thousand files in costs those files and no more; when every file of the index is in
# and the counts reconcile, replace_from_staging swaps each into place, and readers see the old
# release until the moment they see the new one.
#
# Not automatic. A run that finds a new release fails loudly and says how to start the move,
# rather than starting a day-long, 120 GB rebuild on a shared writer by itself:
#
#   MSB_UPGRADE=1 microsoft_buildings/update/run.sh
#
# A staged build is resumed only when it holds the release the index points at now; a half-built
# older release is dropped, since finishing it would only produce a stale table.
MSB_NEXT=microsoft_buildings_next
MSB_FILES_NEXT=microsoft_buildings_files_next

# msb_prepare_next <release> - make sure the staging pair exists and holds only <release>.
msb_prepare_next() {
    local want="$1" have
    if table_exists "$MSB_FILES_NEXT"; then
        # A failed query is not an empty answer: only a ledger that could be read is trusted.
        have="$(ch_query "SELECT any(\`release\`) FROM \`$DB\`.\`$MSB_FILES_NEXT\` FINAL")" \
            || die "$MSB_FILES_NEXT exists but cannot be read; not touching it"
        if [ -n "$have" ] && [ "$have" != "$want" ]; then
            log "the staged build holds release $have, the index is now at $want; starting over"
            ch_query "DROP TABLE \`$DB\`.\`$MSB_NEXT\` $DROP_LIMITS"
            ch_query "DROP TABLE \`$DB\`.\`$MSB_FILES_NEXT\` $DROP_LIMITS"
        fi
    fi
    if table_exists "$MSB_FILES_NEXT" && ! table_exists "$MSB_NEXT"; then
        # A ledger without its data would mark files as loaded that are not.
        die "$MSB_FILES_NEXT exists without $MSB_NEXT; drop it and run again"
    fi
    ch_query "CREATE TABLE IF NOT EXISTS \`$DB\`.\`$MSB_NEXT\` AS \`$DB\`.microsoft_buildings"
    ch_query "CREATE TABLE IF NOT EXISTS \`$DB\`.\`$MSB_FILES_NEXT\` AS \`$DB\`.microsoft_buildings_files"
}

# msb_promote <index> - swap the staged release in, if and only if it is complete and consistent.
msb_promote() {
    local index="$1" want files ledger rows bad
    if [ -n "${MSB_ONLY:-}" ] || [ "${MSB_LIMIT:-0}" != 0 ]; then
        log "MSB_ONLY/MSB_LIMIT is set: the staged build stays in $MSB_NEXT and is not swapped in"
        return 0
    fi
    # The same rows the todo list is built from: every index line with a region, a quadkey and a URL.
    want="$(python3 -I -c 'import csv,sys; print(sum(1 for r in csv.DictReader(open(sys.argv[1], newline="")) if r["Location"].strip() and r["QuadKey"].strip() and r["Url"].strip()))' "$index")"
    files="$(ch_query "SELECT count() FROM \`$DB\`.\`$MSB_FILES_NEXT\` FINAL")"
    if [ "$files" != "$want" ]; then
        warn "the staged build has $files of the $want files in the index; run again to finish it before it can be swapped in"
        return 1
    fi
    bad="$(ch_query "SELECT countIf(rows_loaded != source_rows) + (uniqExact(\`release\`) != 1)
                     FROM \`$DB\`.\`$MSB_FILES_NEXT\` FINAL")"
    [ "$bad" = 0 ] || die "the staged ledger is inconsistent (files short of rows, or two releases); not swapping"
    ledger="$(ch_query "SELECT sum(rows_loaded) FROM \`$DB\`.\`$MSB_FILES_NEXT\` FINAL")"
    rows="$(table_rows "$MSB_NEXT")"
    [ -n "$rows" ] && [ "$rows" = "$ledger" ] \
        || die "$MSB_NEXT holds $rows rows and its ledger says $ledger; not swapping"

    log "swapping in release $(msb_loaded_release "$MSB_FILES_NEXT"): $(printf "%'d" "$rows") buildings, replacing $(printf "%'d" "$(table_rows microsoft_buildings)")"
    # Data first, then the ledger: in between, the monitor's reconciliation would see the new
    # table against the old ledger, for the few minutes the second swap takes. Copy mode, so the
    # old release stays readable until it is replaced. replace_from_staging merges the staging
    # table into one part first, as the live table is (one 118 GiB part at release 2026-02-03),
    # which makes the swap one part's worth of object copies rather than hundreds.
    replace_from_staging microsoft_buildings "$MSB_NEXT"
    replace_from_staging microsoft_buildings_files "$MSB_FILES_NEXT"
    log "now at release $(msb_loaded_release): $(printf "%'d" "$(table_rows microsoft_buildings)") buildings; publish to make it visible"
}

# msb_run <unit-script> - the whole of populate and update, which differ only in schedule.
msb_run() {
    local unit="$1" index have want staged=0 done_f todo count
    ensure_prereqs clickhouse curl wget gzip
    create_tables
    # Fetched fresh every run. It used to be kept in WORK_DIR and reused, and the index is the one
    # thing that says which release is current.
    rm -f "$WORK_DIR/dataset-links.csv"
    index="$(msb_index "$WORK_DIR/dataset-links.csv")" || exit 1
    have="$(msb_loaded_release)" || die "could not read the release of the live ledger; refusing to guess"
    want="$(msb_release "$(awk -F, 'NR==2{print $3}' "$index")")"
    [ -n "$want" ] || die "cannot read a release date out of the first URL of the index"

    if [ -n "$have" ] && [ "$have" != "$want" ]; then
        if [ "${MSB_UPGRADE:-0}" != 1 ]; then
            die "the tables hold release $have and Microsoft has published $want.
  A release is a full reload (about a day, ~120 GB), so it is not started unasked. To build $want
  beside the current one and swap it in when complete - resumable, rerun the same command after
  a failure:
      MSB_UPGRADE=1 $DATASET_DIR/update/run.sh"
        fi
        staged=1
        msb_prepare_next "$want"
        MSB_TABLE="$MSB_NEXT"; MSB_FILES="$MSB_FILES_NEXT"
        export MSB_TABLE MSB_FILES
        log "building release $want in $MSB_TABLE beside release $have"
    fi

    # What is already in, as country<TAB>quadkey. Two columns, not one string with a tab in it:
    # `SELECT country || '\t' || quadkey` builds a value that contains a tab, TabSeparated escapes
    # it to the two characters \t, nothing matched the Python set, and on 2026-11-14 the update
    # reloaded all 30,344 files on top of themselves - 1,410,074,164 rows became exactly twice
    # that. The ledger hid it, being a ReplacingMergeTree on exactly (country, quadkey).
    # A failed read is fatal rather than an empty list: an empty list means "load everything again".
    done_f="$WORK_DIR/loaded.tsv"
    ch_query "SELECT country, quadkey FROM \`$DB\`.\`$MSB_FILES\` FINAL FORMAT TabSeparated" > "$done_f.raw" \
        || die "could not read $MSB_FILES; refusing to treat every file as new"
    sort -u "$done_f.raw" > "$done_f"; rm -f "$done_f.raw"

    todo="$WORK_DIR/todo.tsv"; : > "$todo"
    python3 -I - "$index" "$done_f" "${MSB_ONLY:-}" "${MSB_LIMIT:-0}" >> "$todo" <<'PY'
import csv, sys
index, done_path, only, limit = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4])
want = {s.strip() for s in only.split(",") if s.strip()}
done = set()
with open(done_path) as f:
    for line in f:
        done.add(line.rstrip("\n"))
n = 0
with open(index, newline="") as f:
    for r in csv.DictReader(f):
        loc, qk, url = r["Location"].strip(), r["QuadKey"].strip(), r["Url"].strip()
        if not loc or not qk or not url:
            continue
        if want and loc not in want:
            continue
        if f"{loc}\t{qk}" in done:
            continue
        print(f"{loc}\t{qk}\t{url}")
        n += 1
        if limit and n >= limit:
            break
PY

    count="$(wc -l < "$todo")"
    if [ "$count" -gt 0 ]; then
        log "$count file(s) to load into $MSB_TABLE, $MSB_JOBS at a time"
        # The workers write while this process holds the lock, so they must not try to take it.
        # A failed file is retried on the next run; whether the set is complete is decided below.
        awk -F'\t' '{print $1, $2, $3}' "$todo" \
            | DATASETS_NO_LOCK=1 xargs -P "$MSB_JOBS" -L1 "$unit" --unit || true
        log "$MSB_TABLE: $(table_rows "$MSB_TABLE") buildings across $(table_rows "$MSB_FILES") files"
    else
        log "every file in the index is already in $MSB_FILES"
    fi

    if [ "$staged" = 1 ]; then
        msb_promote "$index"
    elif [ "$count" -gt 0 ]; then
        # Same rule as before the rewrite: files that failed make the run fail, so the cron log shows it.
        local ledgered
        ledgered="$(ch_query "SELECT count() FROM \`$DB\`.\`$MSB_FILES\` FINAL")"
        [ "$ledgered" -ge "$(( $(wc -l < "$done_f") + count ))" ] \
            || die "$(( $(wc -l < "$done_f") + count - ledgered )) file(s) failed to load; they are retried on the next run"
    fi
}

