# NOMAD (https://nomad-lab.eu), the materials-science repository: the search-index record of every
# public entry, read from the v1 API's entries/query.
#
# The API pages with page_after_value over entry_id, up to 10,000 entries a page; a page of the
# fields fetch.py asks for is ~25 MB of JSON (~5 MB gzipped) and takes the server ~23 s to build.
# 19.4 M entries (November 2026) is ~1,950 pages: ~12 h on one connection. To run a few at once
# the id space is cut into 64 shards by the first character of entry_id (the ids are URL-safe
# base64, so - 0-9 A-Z _ a-z, ~300 k entries each), and each shard is paged on its own by a
# range query. Measured 2026-11-29: a range query is answered as fast as the unfiltered one.
#
# The whole table is rebuilt in a staging table and swapped in, because entries are deleted,
# re-processed (new nomad_version, new results) and added all the time, and only a full pass sees
# a deletion. Each shard is fetched to a gzipped file in $NOMAD_DIR, checked against the API's own
# count for the shard, and inserted with a query id that is a function of the shard and the
# build, so a shard whose insert died is undone with drop_parts_of before it is redone; merges on
# the staging table stay stopped until the end, so those parts are still its own. A shard's
# ledger row (a file in $NOMAD_DIR/done) is written after its insert has been counted, and on
# resume a shard with rows in staging but no ledger file is undone and loaded again.
#
# Politeness: NOMAD publishes no rate limit and sends no rate-limit headers. NOMAD_JOBS (default
# 3) shards in flight means three requests at a time. A 401/403/429 raises a marker that stops
# every worker without another request, and the run dies.
#
# License: CC BY 4.0 for all data published in NOMAD (https://nomad-lab.eu/nomad-lab/terms.html).

export NOMAD_API="${NOMAD_API:-https://nomad-lab.eu/prod/v1/api/v1}"
NOMAD_UA="ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)"
NOMAD_JOBS="${NOMAD_JOBS:-3}"
# Smoke tests only: NOMAD_SHARDS='z' loads one shard, NOMAD_LIMIT=2000 stops each shard after that
# many entries (and turns off the count check, and refuses to swap into a table that has more).
NOMAD_SHARDS="${NOMAD_SHARDS:-}"
NOMAD_LIMIT="${NOMAD_LIMIT:-}"
# How far a shard may fall short of, or exceed, the count the API gave for it. Uploads land while
# a shard is being paged (the count is from its last page, entries added behind the cursor are
# missed), so exact equality would fail on an ordinary day; a refusal or a broken cursor is far
# outside this.
NOMAD_SHARD_TOLERANCE="${NOMAD_SHARD_TOLERANCE:-0.002}"

# Byte order, which is Elasticsearch's order for a keyword field.
NOMAD_CHARS='- 0 1 2 3 4 5 6 7 8 9 A B C D E F G H I J K L M N O P Q R S T U V W X Y Z _ a b c d e f g h i j k l m n o p q r s t u v w x y z'

NOMAD_STAGING=nomad_entries_staging
# The build's state - its id, the ledger, the shard files - lives outside the action's WORK_DIR, so
# that a build started by populate is resumed by update and the other way round (they share a lock).
NOMAD_DIR="$STATE_DIR/build"
mkdir -p "$NOMAD_DIR"

nomad_api_total() {
    curl -fsS --max-time 300 --retry 5 --retry-delay 30 -A "$NOMAD_UA" -H 'Content-Type: application/json' \
        -X POST "$NOMAD_API/entries/query" \
        -d '{"owner":"public","pagination":{"page_size":0}}' \
        | python3 -I -c 'import json,sys; print(json.load(sys.stdin)["pagination"]["total"])'
}

# The conversion from the API's JSON to the table. SI units in, angstrom/degrees/eV out:
# 1 eV = 1.602176634e-19 J, 1 eV/angstrom = 1.602176634e-9 N.
nomad_select() {
    local f="$1"
    cat <<SQL
SELECT
    JSONExtractString(raw, 'entry_id') AS entry_id,
    JSONExtractString(raw, 'upload_id') AS upload_id,
    JSONExtractString(raw, 'upload_name') AS upload_name,
    JSONExtractString(raw, 'entry_name') AS entry_name,
    JSONExtractString(raw, 'entry_type') AS entry_type,
    JSONExtractString(raw, 'origin') AS origin,
    JSONExtractString(raw, 'main_author', 'name') AS main_author,
    arrayMap(x -> JSONExtractString(x, 'name'), JSONExtractArrayRaw(raw, 'authors')) AS authors,
    arrayMap(x -> JSONExtractString(x, 'dataset_name'), JSONExtractArrayRaw(raw, 'datasets')) AS dataset_names,
    arrayMap(x -> JSONExtractString(x, 'dataset_id'), JSONExtractArrayRaw(raw, 'datasets')) AS dataset_ids,
    arrayMap(x -> JSONExtractString(x, 'doi'), JSONExtractArrayRaw(raw, 'datasets')) AS dataset_dois,
    JSONExtract(raw, 'references', 'Array(String)') AS references,
    JSONExtractString(raw, 'comment') AS comment,
    JSONExtractString(raw, 'mainfile') AS mainfile,
    JSONExtractString(raw, 'parser_name') AS parser_name,
    JSONExtractString(raw, 'domain') AS domain,
    JSONExtractString(raw, 'external_db') AS external_db,
    JSONExtractString(raw, 'external_id') AS external_id,
    JSONExtractString(raw, 'nomad_version') AS nomad_version,
    JSONExtractBool(raw, 'processed') AS processed,
    parseDateTime64BestEffortOrNull(JSONExtractString(raw, 'entry_create_time'), 3, 'UTC') AS entry_create_time,
    parseDateTime64BestEffortOrNull(JSONExtractString(raw, 'upload_create_time'), 3, 'UTC') AS upload_create_time,
    parseDateTime64BestEffortOrNull(JSONExtractString(raw, 'publish_time'), 3, 'UTC') AS publish_time,
    parseDateTime64BestEffortOrNull(JSONExtractString(raw, 'last_processing_time'), 3, 'UTC') AS last_processing_time,

    JSONExtractString(raw, 'results', 'material', 'material_id') AS material_id,
    JSONExtractString(raw, 'results', 'material', 'material_name') AS material_name,
    JSONExtractString(raw, 'results', 'material', 'chemical_formula_hill') AS formula_hill,
    JSONExtractString(raw, 'results', 'material', 'chemical_formula_reduced') AS formula_reduced,
    JSONExtractString(raw, 'results', 'material', 'chemical_formula_descriptive') AS formula_descriptive,
    JSONExtractString(raw, 'results', 'material', 'chemical_formula_anonymous') AS formula_anonymous,
    JSONExtract(raw, 'results', 'material', 'elements', 'Array(String)') AS elements,
    toUInt8(JSONExtractUInt(raw, 'results', 'material', 'n_elements')) AS n_elements,
    JSONExtractString(raw, 'results', 'material', 'structural_type') AS structural_type,
    JSONExtractString(raw, 'results', 'material', 'dimensionality') AS dimensionality,
    JSONExtractString(raw, 'results', 'material', 'building_block') AS building_block,
    JSONExtractString(raw, 'results', 'material', 'symmetry', 'crystal_system') AS crystal_system,
    JSONExtractString(raw, 'results', 'material', 'symmetry', 'bravais_lattice') AS bravais_lattice,
    JSONExtract(raw, 'results', 'material', 'symmetry', 'space_group_number', 'Nullable(UInt16)') AS space_group_number,
    JSONExtractString(raw, 'results', 'material', 'symmetry', 'space_group_symbol') AS space_group_symbol,
    JSONExtractString(raw, 'results', 'material', 'symmetry', 'point_group') AS point_group,
    JSONExtract(raw, 'results', 'material', 'symmetry', 'hall_number', 'Nullable(UInt16)') AS hall_number,
    JSONExtractString(raw, 'results', 'material', 'symmetry', 'prototype_formula') AS prototype_formula,
    JSONExtractString(raw, 'results', 'material', 'symmetry', 'prototype_aflow_id') AS prototype_aflow_id,
    JSONExtractString(raw, 'results', 'material', 'symmetry', 'strukturbericht_designation') AS strukturbericht,
    JSONExtractString(raw, 'results', 'material', 'symmetry', 'structure_name') AS structure_name,

    JSONExtractString(raw, 'results', 'method', 'method_name') AS method_name,
    JSONExtractString(raw, 'results', 'method', 'workflow_name') AS workflow_name,
    JSONExtractString(raw, 'results', 'method', 'simulation', 'program_name') AS program_name,
    JSONExtractString(raw, 'results', 'method', 'simulation', 'program_version') AS program_version,
    JSONExtractString(raw, 'results', 'method', 'simulation', 'dft', 'xc_functional_type') AS xc_functional_type,
    JSONExtract(raw, 'results', 'method', 'simulation', 'dft', 'xc_functional_names', 'Array(String)') AS xc_functional_names,
    JSONExtractString(raw, 'results', 'method', 'simulation', 'dft', 'basis_set_type') AS basis_set_type,
    JSONExtractString(raw, 'results', 'method', 'simulation', 'dft', 'core_electron_treatment') AS core_electron_treatment,
    JSONExtractString(raw, 'results', 'method', 'simulation', 'dft', 'relativity_method') AS relativity_method,
    JSONExtract(raw, 'results', 'method', 'simulation', 'dft', 'spin_polarized', 'Nullable(Bool)') AS spin_polarized,
    JSONExtractString(raw, 'results', 'method', 'simulation', 'dft', 'van_der_Waals_method') AS van_der_waals_method,

    JSONExtract(raw, 'results', 'properties', 'available_properties', 'Array(String)') AS available_properties,
    JSONExtract(raw, 'results', 'properties', 'n_calculations', 'Nullable(UInt32)') AS n_calculations,
    JSONExtract(raw, 'results', 'properties', 'structures', 'structure_original', 'n_sites', 'Nullable(UInt32)') AS n_sites,
    JSONExtract(raw, 'results', 'properties', 'structures', 'structure_original', 'cell_volume', 'Nullable(Float64)') * 1e30 AS cell_volume,
    JSONExtract(raw, 'results', 'properties', 'structures', 'structure_original', 'lattice_parameters', 'a', 'Nullable(Float64)') * 1e10 AS a,
    JSONExtract(raw, 'results', 'properties', 'structures', 'structure_original', 'lattice_parameters', 'b', 'Nullable(Float64)') * 1e10 AS b,
    JSONExtract(raw, 'results', 'properties', 'structures', 'structure_original', 'lattice_parameters', 'c', 'Nullable(Float64)') * 1e10 AS c,
    degrees(JSONExtract(raw, 'results', 'properties', 'structures', 'structure_original', 'lattice_parameters', 'alpha', 'Nullable(Float64)')) AS alpha,
    degrees(JSONExtract(raw, 'results', 'properties', 'structures', 'structure_original', 'lattice_parameters', 'beta', 'Nullable(Float64)')) AS beta,
    degrees(JSONExtract(raw, 'results', 'properties', 'structures', 'structure_original', 'lattice_parameters', 'gamma', 'Nullable(Float64)')) AS gamma,
    arrayMap(x -> JSONExtractFloat(x, 'value') / 1.602176634e-19,
             JSONExtractArrayRaw(raw, 'results', 'properties', 'electronic', 'band_gap')) AS band_gaps,
    JSONExtract(raw, 'results', 'properties', 'geometry_optimization', 'final_energy_difference', 'Nullable(Float64)') / 1.602176634e-19 AS final_energy_difference,
    JSONExtract(raw, 'results', 'properties', 'geometry_optimization', 'final_force_maximum', 'Nullable(Float64)') / 1.602176634e-9 AS final_force_maximum,
    raw
FROM file('$f', JSONAsString, 'raw String')
SQL
}

# Every output name of nomad_select must be a column of the table: a Native insert drops an unknown
# name in silence and fills the column with its default.
nomad_check_columns() {
    local want got
    want="$(grep -oE '^    [a-z_]+ ' "$DATASET_DIR/nomad_entries.sql" | awk '{print $1}' | sort)"
    got="$(ch_local --query "DESCRIBE ($(nomad_select /dev/null))" | cut -f1 | sort)"
    [ -n "$got" ] && [ "$want" = "$got" ] \
        || die "nomad_select and nomad_entries.sql disagree: $(diff <(echo "$want") <(echo "$got") | grep '^[<>]' | tr '\n' ' ')"
}

# nomad_shard <first char> <next char> <build id> - fetch, check, insert, record. Runs in a worker.
nomad_shard() {
    local c="$1" nxt="$2" build="$3" f rows total qid n tag
    local done_dir="$NOMAD_DIR/done"
    [ ! -e "$NOMAD_DIR/blocked" ] || return 0
    tag="$(printf '%s' "$c" | od -An -tx1 | tr -d ' \n')"
    [ ! -e "$done_dir/$tag" ] || return 0
    f="$NOMAD_DIR/shard-$tag.json.gz"
    qid="nomad-$build-$tag"
    # A shard with rows in staging and no ledger row died between insert and record; undo it.
    drop_parts_of "$NOMAD_STAGING" "$qid"
    local rc=0
    python3 -I "$DATASET_DIR/fetch.py" "$c" "$nxt" "$f" "$NOMAD_LIMIT" 2> "$NOMAD_DIR/shard-$tag.log" || rc=$?
    if [ "$rc" = 3 ]; then
        touch "$NOMAD_DIR/blocked"
        warn "shard $c: NOMAD refused us: $(tail -1 "$NOMAD_DIR/shard-$tag.log")"
        return 1
    elif [ "$rc" != 0 ]; then
        warn "shard $c: fetch failed: $(tail -3 "$NOMAD_DIR/shard-$tag.log" | tr '\n' ' ')"
        return 1
    fi
    read -r rows total < <(grep -oE '^shard .: [0-9]+ rows, api total [0-9]+$' "$NOMAD_DIR/shard-$tag.log" \
        | awk '{print $3, $NF}')
    [ -n "${rows:-}" ] || { warn "shard $c: no summary line from fetch.py"; return 1; }
    if [ -z "$NOMAD_LIMIT" ] && ! python3 -I -c '
import sys
r, t, tol = int(sys.argv[1]), int(sys.argv[2]), float(sys.argv[3])
sys.exit(0 if abs(r - t) <= max(5, tol * t) else 1)' "$rows" "$total" "$NOMAD_SHARD_TOLERANCE"; then
        warn "shard $c: fetched $rows entries, the API counts $total"
        return 1
    fi
    if [ "$rows" -gt 0 ]; then
        INSERT_QUERY_ID="$qid" ch_insert_local "$NOMAD_STAGING" "$(nomad_select "$f")" \
            || { warn "shard $c: insert failed"; drop_parts_of "$NOMAD_STAGING" "$qid"; return 1; }
    fi
    n="$(inserted_rows "$qid")"
    if [ "$rows" -gt 0 ] && [ "$n" != "$rows" ]; then
        warn "shard $c: inserted $n of $rows"
        drop_parts_of "$NOMAD_STAGING" "$qid"
        return 1
    fi
    mkdir -p "$done_dir"
    printf '%s\t%s\t%s\n' "$c" "$rows" "$total" > "$done_dir/$tag"
    rm -f "$f"
    log "shard $c: $rows entries (API: $total)"
}

nomad_run() {
    local build chars c i nxt total shards=() staged expected
    nomad_check_columns

    total="$(nomad_api_total)" || die "could not read the entry count from $NOMAD_API"
    [ "${total:-0}" -gt 1000000 ] || die "the API says it has ${total:-no} public entries"
    log "NOMAD has $total public entries"

    # A build is resumable: the staging table, the build id and the ledger survive a failed run.
    # NOMAD_FRESH=1 throws them away.
    if [ "${NOMAD_FRESH:-0}" = 1 ] || ! table_exists "$NOMAD_STAGING" || [ ! -s "$NOMAD_DIR/build" ]; then
        rm -rf "$NOMAD_DIR/done" "$NOMAD_DIR/build" "$NOMAD_DIR"/shard-*
        create_staging nomad_entries "$NOMAD_STAGING" >/dev/null
        date -u +%Y%m%d%H%M%S > "$NOMAD_DIR/build"
    fi
    build="$(cat "$NOMAD_DIR/build")"
    rm -f "$NOMAD_DIR/blocked"
    ch_query "SYSTEM STOP MERGES \`$DB\`.\`$NOMAD_STAGING\`"
    log "build $build into $NOMAD_STAGING"

    read -ra chars <<<"$NOMAD_CHARS"
    for i in "${!chars[@]}"; do
        c="${chars[$i]}"; nxt="${chars[$((i + 1))]:-}"
        if [ -n "$NOMAD_SHARDS" ] && [[ "$NOMAD_SHARDS" != *"$c"* ]]; then continue; fi
        shards+=("$c" "$nxt")
    done
    # Workers are this dataset's populate script with --unit; they skip the lock, which the
    # parent holds. A failed shard is reported by its missing ledger row below, not by xargs.
    printf '%s\0%s\0' "${shards[@]}" \
        | DATASETS_NO_LOCK=1 xargs -0 -n 2 -P "$NOMAD_JOBS" "$DATASET_DIR/populate/run.sh" --unit "$build" || true
    [ ! -e "$NOMAD_DIR/blocked" ] || die "NOMAD refused our requests; the build is kept, rerun to resume"

    local missing=0
    for ((i = 0; i < ${#shards[@]}; i += 2)); do
        [ -e "$NOMAD_DIR/done/$(printf '%s' "${shards[$i]}" | od -An -tx1 | tr -d ' \n')" ] || missing=$((missing + 1))
    done
    [ "$missing" = 0 ] || die "$missing shard(s) failed; the build is kept, rerun to resume"

    expected="$(cat "$NOMAD_DIR"/done/* | awk -F'\t' '{s += $2} END {print s + 0}')"
    staged="$(table_rows "$NOMAD_STAGING")"
    [ "$staged" = "$expected" ] || die "staging holds $staged rows, the shards fetched $expected"
    if [ -z "$NOMAD_SHARDS$NOMAD_LIMIT" ]; then
        # The shards must add up to the whole: an id starting with a character not in
        # NOMAD_CHARS would be in no shard.
        python3 -I -c '
import sys
s, t, tol = int(sys.argv[1]), int(sys.argv[2]), float(sys.argv[3])
sys.exit(0 if abs(s - t) <= tol * t else 1)' "$staged" "$total" "$NOMAD_SHARD_TOLERANCE" \
            || die "staged $staged entries, the API counts $total in all"
        [ "$(ch_query "SELECT count() = uniqExact(entry_id) FROM \`$DB\`.\`$NOMAD_STAGING\`")" = 1 ] \
            || die "duplicate entry ids in staging"
    else
        local live
        live="$(table_rows nomad_entries)"
        [ "$live" -le "$staged" ] || die "smoke-test build ($staged rows) would replace $live rows; not swapping"
    fi
    replace_from_staging nomad_entries "$NOMAD_STAGING"
    rm -rf "$NOMAD_DIR/done" "$NOMAD_DIR/build" "$NOMAD_DIR"/shard-*
    log "done: $staged entries"
}
