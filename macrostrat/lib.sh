# Macrostrat - the stratigraphic columns, units and names of the University of Wisconsin's
# Macrostrat database, and its compilation of geologic maps. CC BY 4.0.
#
# There is no database dump. Macrostrat's FAQ: "We don't have a great way to bulk-download data
# ... (yet; we are working on it)", and the suggested route for the maps is a prototype tile
# downloader. What there is, measured on 2026-11-29:
#
# - API v2 (https://macrostrat.org/api/v2) answers `?all` on most dictionaries and accepts a list
#   of projects for columns, units, sections and fossils, each in one request of up to 250 MB
#   (units, 12 s). Everything tabular is loaded from it in full: the counts match the database's
#   own (units 133,418 across all projects and statuses = the PostgREST count of the units table).
# - Measurements refuse `?all` ("available data volume may require more precise
#   specification"), so they are taken one measurement type at a time, 124 requests.
# - Geologic map polygons: /geologic_units/map refuses a request without a filter but takes a list
#   of map_ids, and map_ids are dense integers, so harvest_polygons.py walks them a thousand at a
#   time - about 4,600 requests, a few hours, tens of GB of GeoJSON. Map *lines* (faults, contacts)
#   have no API route at all, only vector tiles, and are not loaded.
# - A PostgREST endpoint (https://macrostrat.org/api/pg) exposes many raw tables. It is not used:
#   it is undocumented, carries test views (strat_names_test, ...), and everything in it that is
#   loadable is already here through the documented API.
#
# Errors are a trap: the API answers many of them with HTTP 200 and {"error": ...} (or with 500
# and an empty message, as /sections?all does), so extract.py refuses any response without a
# "success" body, and every table is held to the record count extract.py wrote.

MACRO_API="${MACRO_API:-https://macrostrat.org/api/v2}"
MACRO_UA="ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)"
MACRO_STATUSES="active,in%20process,obsolete"
export MACRO_API

# macro_get <route> <file> - one API request to a file; dies on anything but HTTP 200.
macro_get() {
    local route="$1" out="$2" code
    code="$(curl -sS -A "$MACRO_UA" --retry 4 --retry-delay 10 --max-time 1800 -o "$out" -w '%{http_code}' "$MACRO_API/$route")" \
        || die "GET $route failed"
    [ "$code" = 200 ] || die "GET $route: HTTP $code: $(head -c 300 "$out")"
}

# macro_extract <mode> <response> <jsonl> [kind] - appends the response's records to the jsonl and
# prints how many it wrote.
macro_extract() {
    local mode="$1" in="$2" out="$3" kind="${4:-}" err n
    err="$(python3 -I "$DATASET_DIR/extract.py" "$mode" "$in" ${kind:+"$kind"} 2>&1 >>"$out")" || die "extract $in: $err"
    n="$(sed -n 's/^records \([0-9]*\)$/\1/p' <<<"$err")"
    [ -n "$n" ] || die "extract $in: no record count in: $err"
    echo "$n"
}

# The project ids, from /defs/projects?all. Units, columns, sections and fossils are asked for
# all of them at once.
macro_projects() {
    local f="$WORK_DIR/projects.json" ids
    macro_get "defs/projects?all" "$f"
    ids="$(python3 -I -c 'import json, sys; print(",".join(str(p["project_id"]) for p in json.load(open(sys.argv[1]))["success"]["data"]))' "$f")"
    [ -n "$ids" ] || die "no projects in /defs/projects"
    echo "$ids"
}

# macro_replace <table> <jsonl> <records> <structure> [<extra select>]
#
# Replaces the table with the jsonl - via a staging table, held to the record count - unless the
# ledger already has a load of this table with the same content hash. `structure` names the
# fields the jsonl carries; the rest of the columns are DEFAULT expressions over doc.
macro_replace() {
    local t="$1" file="$2" records="$3" structure="$4" sha s qid rows
    [ "$records" -gt 0 ] || die "$t: no records"
    sha="$(sha256sum "$file" | cut -d' ' -f1)"
    if [ "${MACRO_FORCE:-0}" != 1 ] && [ "$(ch_query "SELECT count() FROM \`$DB\`.macrostrat_loads FINAL
                                                     WHERE table_name = '$t' AND sha256 = '$sha'")" != 0 ]; then
        log "$t: unchanged since the last load ($records records)"; return 0
    fi
    # SELECT * of the file is exactly the fields the structure names, so the DEFAULTs fill the rest.
    s="$(create_staging "$t")"
    qid="macrostrat-$t-${sha:0:16}-$(date -u +%s)"
    INSERT_QUERY_ID="$qid" ch_insert_local "$s" \
        "SELECT * FROM file('$file', JSONEachRow, '$structure')" \
        --input_format_skip_unknown_fields 0 --max_memory_usage 20000000000 \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "$t: the insert failed"; }
    rows="$(inserted_rows "$qid")"
    [ "$rows" = "$records" ] || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "$t: $records records, $rows inserted; not replacing the table"; }
    replace_from_staging "$t" "$s"
    ch_query "INSERT INTO \`$DB\`.macrostrat_loads (table_name, sha256, records, rows_loaded, bytes)
              VALUES ('$t', '$sha', $records, $rows, $(stat -c %s "$file"))" >/dev/null
    log "$t: $(printf "%'d" "$rows") rows"
}

# The tabular part: everything except the map polygons. Minutes.
#
#   MACRO_TABLES="units minerals"   only these (without the macrostrat_ prefix; smoke tests)
#   MACRO_MEASUREMENT_IDS="2 3"     only these measurement types (smoke tests)
macro_load_tables() {
    local projects dir t f n total kind id ids spec
    dir="$WORK_DIR/tables"; rm -rf "$dir"; mkdir -p "$dir"
    projects="$(macro_projects)"
    log "projects: $projects"
    want() { [ -z "${MACRO_TABLES:-}" ] || [[ " $MACRO_TABLES " == *" $1 "* ]]; }

    if want columns; then
        f="$dir/columns.jsonl"; : > "$f"
        macro_get "columns?project_id=$projects&status_code=$MACRO_STATUSES&format=geojson&response=long" "$dir/r.json"
        n="$(macro_extract features "$dir/r.json" "$f")"
        macro_replace macrostrat_columns "$f" "$n" 'doc String, geometry_type String, geom Array(Array(Array(Tuple(Float64, Float64))))'
    fi

    # Units and sections: every project and every status in one request each. Not one request per
    # status: the status filter overlaps - 258 units come back under both active and in process -
    # while the combined request returns each unit once (133,418, the units table's own count).
    # A unit's status is its column's: join macrostrat_columns.status_code on col_id.
    for t in units sections; do
        want "$t" || continue
        f="$dir/$t.jsonl"; : > "$f"
        if [ "$t" = units ]; then
            macro_get "units?project_id=$projects&status_code=$MACRO_STATUSES&response=long" "$dir/r.json"
        else
            macro_get "sections?project_id=$projects&status_code=$MACRO_STATUSES" "$dir/r.json"
        fi
        n="$(macro_extract records "$dir/r.json" "$f")"
        macro_replace "macrostrat_$t" "$f" "$n" 'doc String'
    done

    # Single-request tables.
    for spec in "strat_names defs/strat_names?all" "strat_name_concepts defs/strat_name_concepts?all" \
                "intervals defs/intervals?all" "minerals defs/minerals?all" "refs defs/refs?all" \
                "map_sources defs/sources?all" "drilling_sites defs/drilling_sites?all"; do
        t="${spec%% *}"; want "$t" || continue
        f="$dir/$t.jsonl"; : > "$f"
        macro_get "${spec#* }" "$dir/r.json"
        n="$(macro_extract records "$dir/r.json" "$f")"
        macro_replace "macrostrat_$t" "$f" "$n" 'doc String'
    done

    if want fossils; then
        f="$dir/fossils.jsonl"; : > "$f"
        macro_get "fossils?project_id=$projects&format=geojson" "$dir/r.json"
        n="$(macro_extract features "$dir/r.json" "$f" points)"
        macro_replace macrostrat_fossils "$f" "$n" 'doc String, lng Nullable(Float64), lat Nullable(Float64)'
    fi

    if want definitions; then
        f="$dir/definitions.jsonl"; : > "$f"; total=0
        for kind in lithologies lithology_attributes environments econs structures grainsizes measurements plates timescales projects groups; do
            macro_get "defs/$kind?all" "$dir/r.json"
            n="$(macro_extract records "$dir/r.json" "$f" "$kind")"
            [ "$n" -gt 0 ] || die "definitions: /defs/$kind returned nothing"
            total=$((total + n))
        done
        macro_replace macrostrat_definitions "$f" "$total" 'kind String, id UInt32, name String, doc String'
    fi

    # One request per measurement type. A type with no samples is an empty list, not an error.
    if want measurements; then
        f="$dir/measurements.jsonl"; : > "$f"; total=0
        macro_get "defs/measurements?all" "$dir/defs.json"
        ids="${MACRO_MEASUREMENT_IDS:-$(python3 -I -c 'import json, sys; print(" ".join(str(m["measure_id"]) for m in json.load(open(sys.argv[1]))["success"]["data"]))' "$dir/defs.json")}"
        [ -n "$ids" ] || die "measurements: no measurement types"
        for id in $ids; do
            macro_get "measurements?measurement_id=$id&response=long&show_values" "$dir/r.json"
            n="$(macro_extract records "$dir/r.json" "$f")"
            total=$((total + n))
        done
        log "measurements: $total sample-measurements over $(wc -w <<<"$ids") types"
        macro_replace macrostrat_measurements "$f" "$total" 'doc String'
    fi
    rm -rf "$dir"
}

# The map polygons: harvest every map_id block to disk (resumable), then one insert into staging,
# held to the harvested count, and a swap. A harvest belongs to a month: a run that starts in a new
# month starts a new harvest; one interrupted within the month resumes.
#
#   MACRO_MAP_ID_FROM / MACRO_MAP_ID_TO   walk only this map_id range (smoke tests); TO=0 means
#                                         "until a million ids of nothing" (the default)
#   MACRO_MAP_STOP_AFTER                  empty 1,000-id blocks that end the walk (default 1000)
macro_load_polygons() {
    local run dir summary polygons qid s rows expected from="${MACRO_MAP_ID_FROM:-0}" to="${MACRO_MAP_ID_TO:-0}"
    run="$(date -u +%Y-%m)"
    dir="$WORK_DIR/polygons/$run-$from-$to"
    mkdir -p "$dir"
    log "harvesting map polygons into $dir"
    python3 -I "$DATASET_DIR/harvest_polygons.py" "$dir" "$from" "$to" "${MACRO_MAP_STOP_AFTER:-1000}" \
        || die "the polygon harvest stopped; run again to resume it"
    summary="$dir/summary.json"
    polygons="$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["polygons"])' "$summary")"
    [ "$polygons" -gt 0 ] || die "the harvest found no polygons"
    # Against Macrostrat's own count, on a full walk: the sources' feature counts summed. Measured
    # 2026-11-29 the sum is 2,996,049 while the map_id space holds more (the counts in
    # /defs/sources lag); far fewer than the sum means the walk stopped early.
    if [ "$from" = 0 ] && [ "$to" = 0 ]; then
        macro_get "defs/sources?all" "$WORK_DIR/sources.json"
        expected="$(python3 -I -c 'import json, sys; print(sum(s.get("features") or 0 for s in json.load(open(sys.argv[1]))["success"]["data"]))' "$WORK_DIR/sources.json")"
        [ "$polygons" -ge $((expected * 9 / 10)) ] || die "harvested $polygons polygons, the sources count $expected; not replacing the table"
    fi
    s="$(create_staging macrostrat_map_polygons)"
    qid="macrostrat-map-polygons-$run-$(date -u +%s)"
    # max_threads: the files are gzip and many, and each thread holds a block of large polygons.
    INSERT_QUERY_ID="$qid" ch_insert_local "$s" "
        SELECT map_id, source_id, scale, name, strat_name, lith, descrip, comments,
               macro_units, strat_names, liths, t_int_id, t_int_age, t_int_name, b_int_id, b_int_age, b_int_name,
               t_age, b_age, best_int_name, color, geometry_type, geom
        FROM file('$dir/*.jsonl.gz', JSONEachRow,
            'map_id UInt32, source_id UInt32, scale String, name String, strat_name String, lith String,
             descrip String, comments String, macro_units Array(UInt32), strat_names Array(UInt32),
             liths Array(UInt32), t_int_id Nullable(UInt32), t_int_age Nullable(Float64), t_int_name String,
             b_int_id Nullable(UInt32), b_int_age Nullable(Float64), b_int_name String, t_age Nullable(Float64),
             b_age Nullable(Float64), best_int_name String, color String, geometry_type String,
             geom Array(Array(Array(Tuple(Float64, Float64))))')" \
        --max_threads 8 --max_memory_usage 30000000000 \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "the polygon insert failed"; }
    rows="$(inserted_rows "$qid")"
    [ "$rows" = "$polygons" ] || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "harvested $polygons polygons, inserted $rows; not replacing the table"; }
    # A field the structure names but the rows lack loads as its default (JSONEachRow matches by
    # name), so a renamed API field would arrive as zeros and empty strings; map_id 0 is the tell.
    [ "$(ch_query "SELECT countIf(map_id = 0 OR source_id = 0) FROM \`$DB\`.\`$s\`")" = 0 ] \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "polygons with map_id or source_id 0: the API's field names have changed"; }
    replace_from_staging macrostrat_map_polygons "$s"
    ch_query "INSERT INTO \`$DB\`.macrostrat_loads (table_name, sha256, records, rows_loaded, bytes)
              VALUES ('macrostrat_map_polygons', '$run-$from-$to', $polygons, $rows, $(du -sb "$dir" | cut -f1))" >/dev/null
    log "map polygons: $(printf "%'d" "$rows")"
    rm -rf "$dir"
}
