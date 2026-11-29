# AFLOW, the Duke University materials database: https://aflow.org - every entry, all 209 properties,
# from the AFLUX search API (https://aflow.org/API/aflux/, Rose et al., Comput. Mater. Sci. 137, 362
# (2017)). AFLOW publishes no bulk export; AFLUX is the documented way to retrieve its data, and
# its own help says "Summoning the zeroth page returns all possible results ... we suggest wget,
# curl or some other direct method for full retrieval".
#
# 2,981,853 entries on 2026-11-29, about 15 KB of JSON each: ~45 GB to download. Measured:
#
# - Offset paging over the whole collection does not work: paging(2900,1000) with all properties
#   ran into the server's 30-second limit and the connection was dropped. Pages near the start
#   take 8.6 s for 1,000 entries.
# - Slicing by auid prefix does: an auid is aflow: plus sixteen hex digits of a hash, so
#   auid('aflow:0a1'*) selects 1/4096 of AFLOW (704 entries, 10.6 MB) and $paging(0) returns all of
#   it in one response, in 1.3 s. 4,096 such requests are the whole database.
#
# So the unit of work is two hex digits (1/256, ~11,600 entries), fetched as sixteen sequential
# requests of three digits, one at a time with a pause between - one connection, never parallel.
# Measured: 72-76 s a unit (sixteen requests, the pauses and the insert), about five hours for
# everything. AFLUX documents no rate limit; this is deliberately slower than it allows.
#
# A build goes into a staging table unit by unit, with a ledger row per unit, and is resumable: a
# restarted run continues the build in progress. The table is a ReplacingMergeTree on auid, so a
# unit loaded twice (a run killed between its insert and its ledger row) collapses back to one
# copy; the insert's query id is a function of the unit and its parts are dropped before a retry
# besides. When all 256 units are in, the staging table must hold - counted FINAL - exactly the
# entries the ledger says were fetched, and at least AFLOW_MIN_SHARE of the AFLUX total counted when
# the build started; then it is swapped in.
#
# A refusal is not a per-unit problem here: the loader is sequential and dies on the first request
# that fails after retries, or that returns anything but a JSON array.
#
# Licence: "The data included within the aflow.org repository is free for scientific, academic and
# non-commercial purposes. Any other use is prohibited." (AFLUX help). See LICENSE-aflow.txt.
#
# Smoke tests: AFLOW_PREFIXES="0a 0b" loads only those units and does not swap; AFLOW_PAUSE=<s>.

AFLOW_API="${AFLOW_API:-https://aflow.org/API/aflux/}"
AFLOW_UA="ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)"
AFLOW_PAUSE="${AFLOW_PAUSE:-1}"
AFLOW_MIN_SHARE="${AFLOW_MIN_SHARE:-0.999}"

# aflux <summons> <output file>: one AFLUX request, retried; dies on anything but HTTP 200.
aflux() {
    local summons="$1" out="$2" code try
    for try in 1 2 3 4; do
        code="$(curl -sS -A "$AFLOW_UA" --max-time 300 -o "$out" -w '%{http_code}' "$AFLOW_API?$summons" 2>/dev/null)" || code="${code:-000}"
        [ "$code" = 200 ] && return 0
        warn "AFLUX answered HTTP $code for ?$summons (attempt $try)"
        sleep $((try * 30))
    done
    die "AFLUX refused ?$summons with HTTP $code four times; stopping (a sequential loader does not skip units)"
}

# The AFLUX count of every entry with an auid: the "1 of N" of the first page.
aflow_total() {
    local f="$WORK_DIR/total.json" n
    aflux "auid(*),\$aurl,paging(1,1),format(json)" "$f"
    n="$(grep -oE '"1 of [0-9]+"' "$f" | grep -oE '[0-9]+' | tail -n 1 || true)"
    [ -n "$n" ] && [ "$n" -gt 0 ] || die "could not read the AFLUX total from $(head -c 200 "$f")"
    echo "$n"
}

# SQL fragments over the record `j`.
an()  { echo "toFloat64OrNull(JSONExtractRaw(j, '$1'))"; }
as_() { echo "if(JSONType(j, '$1') = 'String', JSONExtractString(j, '$1'), '')"; }
afa() { echo "arrayMap(x -> ifNull(x, nan), JSONExtract(j, '$1', 'Array(Nullable(Float64))'))"; }
afm() { echo "arrayMap(r -> arrayMap(x -> ifNull(x, nan), r), JSONExtract(j, '$1', 'Array(Array(Nullable(Float64)))'))"; }

aflow_select() {
    cat <<SQL
        JSONExtractString(j, 'auid') AS auid, JSONExtractString(j, 'aurl') AS aurl,
        $(as_ catalog) AS catalog, $(as_ compound) AS compound, $(as_ prototype) AS prototype,
        JSONExtract(j, 'species', 'Array(String)') AS species,
        toUInt8(ifNull($(an nspecies), 0)) AS nspecies, toUInt32(ifNull($(an natoms), 0)) AS natoms,
        arrayMap(x -> toUInt32(x), $(afa composition)) AS composition,
        $(afa stoichiometry) AS stoichiometry,
        toUInt16OrNull(JSONExtractRaw(j, 'spacegroup_relax')) AS spacegroup_relax,
        toUInt16OrNull(JSONExtractRaw(j, 'spacegroup_orig')) AS spacegroup_orig,
        $(as_ Pearson_symbol_relax) AS pearson_symbol_relax, $(as_ crystal_system) AS crystal_system,
        $(as_ Bravais_lattice_relax) AS bravais_lattice_relax,
        $(as_ aflow_prototype_label_relax) AS prototype_label_relax,
        JSONExtract(j, 'aflow_prototype_params_list_relax', 'Array(String)') AS prototype_params_list,
        $(afa aflow_prototype_params_values_relax) AS prototype_params_values,
        $(afa geometry) AS geometry,
        $(afm positions_fractional) AS positions_fractional, $(afm positions_cartesian) AS positions_cartesian,
        $(an density) AS density, $(an volume_cell) AS volume_cell, $(an volume_atom) AS volume_atom,
        $(an energy_atom) AS energy_atom, $(an enthalpy_atom) AS enthalpy_atom,
        $(an enthalpy_formation_atom) AS enthalpy_formation_atom,
        $(an enthalpy_formation_cce_300K_atom) AS enthalpy_formation_cce_300K_atom,
        $(an enthalpy_formation_cce_0K_atom) AS enthalpy_formation_cce_0K_atom,
        $(an entropic_temperature) AS entropic_temperature, $(an distance_hull) AS distance_hull,
        $(an Egap) AS egap, $(an Egap_fit) AS egap_fit, $(as_ Egap_type) AS egap_type, $(an spin_atom) AS spin_atom,
        $(an ael_bulk_modulus_vrh) AS ael_bulk_modulus_vrh, $(an ael_shear_modulus_vrh) AS ael_shear_modulus_vrh,
        $(an ael_youngs_modulus_vrh) AS ael_youngs_modulus_vrh, $(an ael_poisson_ratio) AS ael_poisson_ratio,
        $(an ael_elastic_anisotropy) AS ael_elastic_anisotropy, $(an ael_debye_temperature) AS ael_debye_temperature,
        $(an agl_debye) AS agl_debye, $(an agl_thermal_conductivity_300K) AS agl_thermal_conductivity_300K,
        $(an agl_heat_capacity_Cp_300K) AS agl_heat_capacity_cp_300K,
        $(an agl_thermal_expansion_300K) AS agl_thermal_expansion_300K, $(an agl_gruneisen) AS agl_gruneisen,
        $(afa bader_net_charges) AS bader_net_charges,
        JSONExtract(j, 'dft_type', 'Array(String)') AS dft_type,
        JSONExtract(j, 'species_pp', 'Array(String)') AS species_pp,
        toUInt8(ifNull($(an ldau_type), 0)) AS ldau_type, $(afa ldau_u) AS ldau_u,
        $(as_ code) AS code, $(as_ aflow_version) AS aflow_version,
        -- A string for most entries, a list of dates for some (63 of 704 in one slice).
        if(JSONType(j, 'aflowlib_date') = 'Array', arrayStringConcat(JSONExtract(j, 'aflowlib_date', 'Array(String)'), ' '),
           $(as_ aflowlib_date)) AS aflowlib_date,
        j AS record
SQL
}

# aflow_unit <build> <prefix> <staging> <source total>
aflow_unit() {
    local build="$1" p="$2" s="$3" total="$4" d n=0 distinct=0 bad=0 bytes=0 f c qid got
    d="$WORK_DIR/unit-$p"; rm -rf "$d"; mkdir -p "$d"
    for c in 0 1 2 3 4 5 6 7 8 9 a b c d e f; do
        f="$d/$p$c.json"
        aflux "auid(%27aflow:$p$c%27*),*,\$paging(0),format(json)" "$f"
        # $paging(0) answers with a bare JSON array; anything else is an error page.
        [ "$(head -c 1 "$f")" = '[' ] || die "aflow:$p$c: AFLUX did not return a JSON array: $(head -c 200 "$f")"
        sleep "$AFLOW_PAUSE"
    done
    # AFLUX can return an entry twice in one response (one auid of 11,549 in aflow:0a); the table
    # keeps one, and the ledger records both numbers.
    read -r n distinct bad < <(ch_local --query "
        SELECT count(), uniqExact(JSONExtractString(json, 'auid')), countIf(NOT isValidJSON(json))
        FROM file('$d/*.json', JSONAsString)" --output-format TSV) \
        || die "aflow:$p: could not count"
    # JSON functions return defaults for an invalid document (JARVIS has bare NaNs); refuse rather than load blanks.
    [ "$bad" = 0 ] || die "aflow:$p: $bad entries are not valid JSON"
    bytes="$(cat "$d"/*.json | wc -c)"
    [ "$n" -gt 0 ] || die "aflow:$p: AFLUX returned no entries for a sixteenth of the hash space"
    qid="aflow_${build//[^0-9]/}_$p"
    drop_parts_of "$s" "$qid"
    INSERT_QUERY_ID="$qid" ch_insert_local "$s" "SELECT $(aflow_select) FROM (SELECT json AS j FROM file('$d/*.json', JSONAsString))" \
        || { drop_parts_of "$s" "$qid"; die "aflow:$p: the insert failed"; }
    got="$(inserted_rows "$qid")"
    [ "$got" = "$n" ] || die "aflow:$p: inserted $got rows of $n entries"
    ch_query "INSERT INTO \`$DB\`.aflow_slices (build, prefix, rows, fetched, bytes, source_total, swapped)
              VALUES ('$build', '$p', $distinct, $n, $bytes, $total, 0)"
    rm -rf "$d"
    log "aflow:$p: $distinct entries ($n fetched), $(numfmt --to=iec "$bytes")"
}

aflow_run() {
    local s=aflow_entries_staging build total p done_list n expected staged
    build="$(state_get build)"
    if [ -n "$build" ] && table_exists "$s"; then
        total="$(ch_query "SELECT any(source_total) FROM \`$DB\`.aflow_slices WHERE build = '$build'")"
        [ -n "$total" ] && [ "$total" -gt 0 ] || total="$(aflow_total)"
        log "continuing build $build (AFLUX total $total)"
    else
        build="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
        total="$(aflow_total)"
        create_staging aflow_entries "$s" >/dev/null
        state_set build "$build"
        log "starting build $build: $total entries on AFLUX"
    fi
    done_list="$(ch_query "SELECT prefix FROM \`$DB\`.aflow_slices WHERE build = '$build'")"
    for p in ${AFLOW_PREFIXES:-$(printf '%02x ' $(seq 0 255))}; do
        grep -qx "$p" <<<"$done_list" && continue
        aflow_unit "$build" "$p" "$s" "$total"
    done
    if [ -n "${AFLOW_PREFIXES:-}" ]; then
        log "smoke test: units ${AFLOW_PREFIXES} are in $s; not swapping"
        return 0
    fi
    n="$(ch_query "SELECT uniqExact(prefix) FROM \`$DB\`.aflow_slices WHERE build = '$build' AND prefix != 'all'")"
    [ "$n" = 256 ] || die "build $build has $n of 256 units"
    expected="$(ch_query "SELECT sum(rows) FROM \`$DB\`.aflow_slices WHERE build = '$build' AND prefix != 'all'")"
    staged="$(ch_query "SELECT count() FROM \`$DB\`.\`$s\` FINAL")"
    [ "$staged" = "$expected" ] || die "build $build: staged $staged distinct entries, the units fetched $expected distinct"
    [ "$(sql_scalar "$staged >= $AFLOW_MIN_SHARE * $total")" = 1 ] \
        || die "build $build: $staged entries is less than $AFLOW_MIN_SHARE of the $total AFLUX counted"
    replace_from_staging aflow_entries "$s"
    ch_query "INSERT INTO \`$DB\`.aflow_slices (build, prefix, rows, fetched, bytes, source_total, swapped)
              VALUES ('$build', 'all', $staged, 0, 0, $total, 1)"
    state_set build ""
    log "done: build $build, $staged entries (AFLUX counted $total at the start)"
}

# The update's cheap question: has the AFLUX total moved since the last swapped build?
aflow_changed() {
    local last now
    last="$(ch_query "SELECT argMax(source_total, loaded_at) FROM \`$DB\`.aflow_slices WHERE swapped = 1")"
    now="$(aflow_total)"
    log "AFLUX total now $now, at the last build ${last:-none}"
    [ "$now" != "${last:-0}" ]
}
