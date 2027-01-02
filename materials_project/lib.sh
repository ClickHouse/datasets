# The Materials Project: computed properties of every known and many hypothetical inorganic crystals,
# https://materialsproject.org - from its public AWS Open Data bucket, s3://materialsproject-build
# (us-east-1, anonymous), which holds the builds behind the MP API as Delta Lake tables:
#
#   collections/<collection>/   _delta_log/*.json + part-*.parquet
#
# Five collections are loaded, each into its own table, each replaced whole when its live files
# change: summary (280 k materials), thermo (489 k: one per material per functional scheme),
# elasticity (13 k tensors), insertion-electrodes (6.8 k battery electrodes) and robocrys (270 k
# text descriptions). About 1.25 GB of parquet in all; a full load is a few minutes.
#
# Three traps, each found by measuring:
#
# - A directory listing is not the table. insertion-electrodes/ holds a stale parquet file the
#   Delta log removed, and a glob doubles every electrode. delta_files.py replays the log and the
#   loader reads exactly the live files it names, then holds the staged count to the log's own
#   numRecords.
# - material_id is no longer mp-<integer>. Since database version 2026.04.13 MP stores ids as
#   base-26 letters padded to eight (mp-149 is mp-aaaaaaft). The tables keep MP's form and add
#   legacy_material_id, decoded here, because the integer form is what every paper cites.
# - The robocrys collection holds 1,000 materials twice (identical text, written hours apart).
#   The newest of each is kept and the ledger records how many were dropped.
#
# License: CC BY 4.0 for MP's own data (builder_meta.license = 'BY-C'); CC BY-NC 4.0 for the
# 117 k materials from GNoME ('BY-NC', batch_id gnome_r2scan_statics). Both are kept, with the
# license in a column of every table that has it. See README.md.
#
# Smoke tests: MP_COLLECTIONS="summary robocrys" loads only those; MP_LIMIT=<n> loads n rows of
# each, skips the count check and writes no ledger row. MP_FORCE=1 reloads unchanged collections.

MP_BUCKET_URL="${MP_BUCKET_URL:-https://materialsproject-build.s3.amazonaws.com}"
# current-build/collections until December 2026, when it was emptied; collections/<name> is now one
# Delta table over all releases and delta_files.py picks the newest.
MP_PREFIX="${MP_PREFIX:-collections}"
MP_ALL_COLLECTIONS="summary thermo elasticity insertion-electrodes robocrys"

# SQL: the numeric value of an MP id, both forms. mp-aaaaaaft -> 149 (a=0 ... z=25), mp-149 -> 149.
mp_number_sql() {
    echo "if(match($1, '^mp-[a-z]+\$'),
              arrayFold((acc, c) -> acc * 26 + toUInt64(c - 97), arrayMap(x -> ascii(x), splitByString('', substring($1, 4))), toUInt64(0)),
              toUInt64OrZero(substring($1, 4)))"
}
# SQL: the legacy integer form, for ids up to mp-3347529 (MP's cut-off; newer ones have none).
mp_legacy_sql() {
    local n; n="$(mp_number_sql "$1")"
    echo "if(match($1, '^mp-[a-z]+\$') AND ($n) <= 3347529, concat('mp-', toString($n)), $1)"
}
# SQL fragments for nullable source fields.
mp_str()  { echo "ifNull($1, '')"; }
mp_strs() { echo "arrayMap(x -> ifNull(x, ''), $1)"; }
mp_decomp() { echo "CAST(arrayMap(d -> (ifNull(d.material_id, ''), ifNull(d.formula, ''), ifNull(d.amount, nan)), $1), 'Array(Tuple(material_id String, formula String, amount Float64))')"; }

# mp_load <collection> <table> <select list> [<dedup key>]
# Replaces <table> with the collection's live files when they have changed since the last load.
mp_load() {
    local coll="$1" table="$2" select="$3" key="${4:-}"
    local url="$MP_BUCKET_URL/$MP_PREFIX/$coll" paths listing fp src_rows bytes files_sql src last s n dup=0 tail=""
    listing="$(python3 -I "$DATASET_DIR/delta_files.py" "$url")" || die "$coll: could not read the Delta log at $url"
    [ -n "$listing" ] || die "$coll: the Delta log names no live files"
    fp="$(cut -f1,2 <<<"$listing" | md5sum | cut -c1-32)"
    src_rows="$(awk -F'\t' '{s += $3} END {print s + 0}' <<<"$listing")"
    bytes="$(awk -F'\t' '{s += $2} END {print s + 0}' <<<"$listing")"
    [ "$src_rows" -gt 0 ] || die "$coll: the log says the table is empty"
    files_sql="$(cut -f1 <<<"$listing" | sed "s/.*/'&'/" | paste -sd, -)"
    # A key can hold a literal %2B (thermo_type=GGA_GGA%2BU), which in a URL is %252B.
    paths="$(cut -f1 <<<"$listing" | sed 's/%/%25/g' | paste -sd, -)"
    # One file is the URL itself: a {a} with no comma is not a glob, it is sent as literal braces.
    if [ "$(wc -l <<<"$listing")" = 1 ]; then
        src="s3('$url/$paths', NOSIGN, 'Parquet')"
    else
        src="s3('$url/{$paths}', NOSIGN, 'Parquet')"
    fi

    last="$(ch_query "SELECT fingerprint FROM \`$DB\`.materials_project_builds WHERE collection = '$coll' ORDER BY loaded_at DESC LIMIT 1")"
    if [ "$last" = "$fp" ] && [ "${MP_FORCE:-0}" != 1 ] && [ -z "${MP_LIMIT:-}" ] && [ "$(table_rows "$table")" -gt 0 ]; then
        log "$coll: unchanged ($src_rows rows, $fp); nothing to do"
        return 0
    fi
    log "$coll: loading $src_rows rows, $(numfmt --to=iec "$bytes") of parquet, into $table"

    [ -z "$key" ] || tail="ORDER BY last_updated DESC LIMIT 1 BY $key"
    [ -z "${MP_LIMIT:-}" ] || tail="$tail LIMIT ${MP_LIMIT}"
    s="$(create_staging "$table")"
    ch_insert_local "$s" "SELECT $select FROM $src AS s $tail" || die "$coll: the load failed"
    n="$(table_rows "$s")"
    if [ -n "${MP_LIMIT:-}" ]; then
        replace_from_staging "$table" "$s"
        log "$coll: smoke test, $n rows (MP_LIMIT=$MP_LIMIT); no ledger row written"
        return 0
    fi
    if [ -n "$key" ]; then
        dup="$(ch_local --query "SELECT count() - uniqExact($key) FROM $src")" || die "$coll: could not count duplicates"
    fi
    [ "$n" = "$((src_rows - dup))" ] || die "$coll: staged $n rows, the Delta log says $src_rows (less $dup duplicates)"
    replace_from_staging "$table" "$s"
    ch_query "INSERT INTO \`$DB\`.materials_project_builds (collection, fingerprint, files, bytes, source_rows, duplicates, loaded_rows)
              VALUES ('$coll', '$fp', [$files_sql], $bytes, $src_rows, $dup, $n)"
    log "$coll: $n rows${key:+ ($dup source duplicates dropped)}"
}

mp_select_summary() {
    cat <<SQL
        $(mp_str material_id) AS material_id,
        $(mp_legacy_sql "ifNull(material_id, '')") AS legacy_material_id,
        $(mp_number_sql "ifNull(material_id, '')") AS material_number,
        $(mp_str formula_pretty) AS formula_pretty,
        $(mp_str formula_anonymous) AS formula_anonymous,
        $(mp_str chemsys) AS chemsys,
        $(mp_strs elements) AS elements,
        toUInt8(ifNull(nelements, 0)) AS nelements,
        toUInt32(ifNull(nsites, 0)) AS nsites,
        mapApply((k, v) -> (k, ifNull(v, nan)), composition) AS composition,
        mapApply((k, v) -> (k, ifNull(v, nan)), composition_reduced) AS composition_reduced,
        ifNull(volume, nan) AS volume, ifNull(density, nan) AS density, ifNull(density_atomic, nan) AS density_atomic,
        ifNull(symmetry.crystal_system, '') AS crystal_system,
        ifNull(symmetry.symbol, '') AS spacegroup_symbol,
        toUInt16(ifNull(symmetry.number, 0)) AS spacegroup_number,
        ifNull(symmetry.point_group, '') AS point_group,
        ifNull(structure.lattice.a, nan) AS lattice_a, ifNull(structure.lattice.b, nan) AS lattice_b,
        ifNull(structure.lattice.c, nan) AS lattice_c, ifNull(structure.lattice.alpha, nan) AS lattice_alpha,
        ifNull(structure.lattice.beta, nan) AS lattice_beta, ifNull(structure.lattice.gamma, nan) AS lattice_gamma,
        arrayMap(r -> arrayMap(x -> ifNull(x, nan), r), structure.lattice.matrix) AS lattice_matrix,
        arrayMap(t -> ifNull(t.species[1].element, ''), structure.sites) AS site_species,
        arrayMap(t -> arrayMap(x -> ifNull(x, nan), t.abc), structure.sites) AS site_frac_coords,
        arrayMap(t -> t.properties.magmom, structure.sites) AS site_magmoms,
        toJSONString(structure) AS structure,
        energy_per_atom, uncorrected_energy_per_atom, formation_energy_per_atom, energy_above_hull, is_stable,
        equilibrium_reaction_energy_per_atom,
        $(mp_decomp decomposes_to) AS decomposes_to,
        band_gap, cbm, vbm, efermi, is_gap_direct, is_metal,
        is_magnetic, $(mp_str ordering) AS ordering, total_magnetization, total_magnetization_normalized_vol,
        total_magnetization_normalized_formula_units,
        toUInt32OrNull(toString(num_magnetic_sites)) AS num_magnetic_sites,
        toUInt32OrNull(toString(num_unique_magnetic_sites)) AS num_unique_magnetic_sites,
        $(mp_strs types_of_magnetic_species) AS types_of_magnetic_species,
        bulk_modulus['voigt'] AS bulk_modulus_voigt, bulk_modulus['reuss'] AS bulk_modulus_reuss, bulk_modulus['vrh'] AS bulk_modulus_vrh,
        shear_modulus['voigt'] AS shear_modulus_voigt, shear_modulus['reuss'] AS shear_modulus_reuss, shear_modulus['vrh'] AS shear_modulus_vrh,
        universal_anisotropy, homogeneous_poisson,
        e_total AS dielectric_total, e_ionic AS dielectric_ionic, e_electronic AS dielectric_electronic,
        n AS refractive_index, e_ij_max AS piezo_eij_max,
        weighted_surface_energy, weighted_surface_energy_EV_PER_ANG2 AS weighted_surface_energy_ev_per_ang2,
        weighted_work_function, surface_anisotropy, shape_factor, has_reconstructed,
        $(mp_strs possible_species) AS possible_species,
        ifNull(theoretical, false) AS theoretical,
        mapApply((k, v) -> (k, arrayMap(x -> ifNull(x, ''), v)), database_IDs) AS database_ids,
        mapKeys(mapFilter((k, v) -> ifNull(v, false), has_props)) AS has_props,
        $(mp_strs task_ids) AS task_ids,
        ifNull(deprecated, false) AS deprecated,
        $(mp_strs deprecation_reasons) AS deprecation_reasons,
        $(mp_strs warnings) AS warnings,
        ifNull(last_updated, toDateTime64(0, 6, 'UTC')) AS last_updated,
        ifNull(builder_meta.batch_id, '') AS batch_id,
        ifNull(builder_meta.license, '') AS license
SQL
}

mp_select_thermo() {
    cat <<SQL
        $(mp_str material_id) AS material_id,
        $(mp_legacy_sql "ifNull(material_id, '')") AS legacy_material_id,
        -- A partition of the path now, not a column of the file, hence encoded: GGA_GGA%2BU.
        decodeURLComponent(toString(ifNull(s.thermo_type, ''))) AS thermo_type,
        $(mp_str formula_pretty) AS formula_pretty,
        $(mp_str chemsys) AS chemsys,
        $(mp_strs elements) AS elements,
        toUInt8(ifNull(nelements, 0)) AS nelements,
        toUInt32(ifNull(nsites, 0)) AS nsites,
        toUInt16(ifNull(symmetry.number, 0)) AS spacegroup_number,
        $(mp_str energy_type) AS energy_type,
        $(mp_strs entry_types) AS entry_types,
        energy_per_atom, uncorrected_energy_per_atom,
        energy_uncertainy_per_atom AS energy_uncertainty_per_atom,
        formation_energy_per_atom, energy_above_hull, is_stable, equilibrium_reaction_energy_per_atom,
        decomposition_enthalpy,
        $(mp_decomp decomposes_to) AS decomposes_to,
        $(mp_decomp decomposition_enthalpy_decomposes_to) AS decomposition_enthalpy_decomposes_to,
        ifNull(deprecated, false) AS deprecated,
        ifNull(last_updated, toDateTime64(0, 6, 'UTC')) AS last_updated,
        ifNull(builder_meta.batch_id, '') AS batch_id,
        ifNull(builder_meta.license, '') AS license
SQL
}

mp_select_elasticity() {
    cat <<SQL
        $(mp_str material_id) AS material_id,
        $(mp_legacy_sql "ifNull(material_id, '')") AS legacy_material_id,
        $(mp_str formula_pretty) AS formula_pretty,
        $(mp_str chemsys) AS chemsys,
        $(mp_strs elements) AS elements,
        toUInt32(ifNull(nsites, 0)) AS nsites,
        ifNull(symmetry.crystal_system, '') AS crystal_system,
        ifNull(symmetry.symbol, '') AS spacegroup_symbol,
        toUInt16(ifNull(symmetry.number, 0)) AS spacegroup_number,
        ifNull(density, nan) AS density,
        arrayMap(r -> arrayMap(x -> ifNull(x, nan), r), elastic_tensor.raw) AS elastic_tensor,
        arrayMap(r -> arrayMap(x -> ifNull(x, nan), r), elastic_tensor.ieee_format) AS elastic_tensor_ieee,
        arrayMap(r -> arrayMap(x -> ifNull(x, nan), r), compliance_tensor.ieee_format) AS compliance_tensor_ieee,
        bulk_modulus.voigt AS bulk_modulus_voigt, bulk_modulus.reuss AS bulk_modulus_reuss, bulk_modulus.vrh AS bulk_modulus_vrh,
        shear_modulus.voigt AS shear_modulus_voigt, shear_modulus.reuss AS shear_modulus_reuss, shear_modulus.vrh AS shear_modulus_vrh,
        universal_anisotropy, homogeneous_poisson, debye_temperature,
        sound_velocity.transverse AS sound_velocity_transverse,
        sound_velocity.longitudinal AS sound_velocity_longitudinal,
        sound_velocity.snyder_acoustic AS sound_velocity_snyder_acoustic,
        sound_velocity.snyder_optical AS sound_velocity_snyder_optical,
        sound_velocity.snyder_total AS sound_velocity_snyder_total,
        thermal_conductivity.clarke AS thermal_conductivity_clarke,
        thermal_conductivity.cahill AS thermal_conductivity_cahill,
        $(mp_str fitting_method) AS fitting_method,
        $(mp_str state) AS state,
        $(mp_strs warnings) AS warnings,
        ifNull(deprecated, false) AS deprecated,
        ifNull(last_updated, toDateTime64(0, 6, 'UTC')) AS last_updated,
        ifNull(builder_meta.license, '') AS license
SQL
}

mp_select_insertion_electrodes() {
    cat <<SQL
        $(mp_str working_ion) AS working_ion,
        $(mp_str battery_formula) AS battery_formula,
        $(mp_str framework_formula) AS framework_formula,
        mapApply((k, v) -> (k, ifNull(v, nan)), framework) AS framework,
        $(mp_str chemsys) AS chemsys,
        $(mp_strs elements) AS elements,
        toUInt8(ifNull(nelements, 0)) AS nelements,
        $(mp_str formula_anonymous) AS formula_anonymous,
        $(mp_str formula_charge) AS formula_charge,
        $(mp_str formula_discharge) AS formula_discharge,
        $(mp_str id_charge) AS id_charge,
        $(mp_str id_discharge) AS id_discharge,
        $(mp_strs material_ids) AS material_ids,
        toUInt16(ifNull(num_steps, 0)) AS num_steps,
        max_voltage_step, average_voltage, capacity_grav, capacity_vol, energy_grav, energy_vol, max_delta_volume,
        fracA_charge AS fraca_charge, fracA_discharge AS fraca_discharge,
        stability_charge, stability_discharge,
        arrayMap(p -> (ifNull(p.formula_charge, ''), ifNull(p.formula_discharge, ''), ifNull(p.id_charge, ''), ifNull(p.id_discharge, ''),
                       ifNull(p.average_voltage, nan), ifNull(p.capacity_grav, nan), ifNull(p.capacity_vol, nan),
                       ifNull(p.energy_grav, nan), ifNull(p.energy_vol, nan), ifNull(p.max_delta_volume, nan),
                       ifNull(p.stability_charge, nan), ifNull(p.stability_discharge, nan)), adj_pairs) AS steps,
        $(mp_strs warnings) AS warnings,
        ifNull(last_updated, toDateTime64(0, 6, 'UTC')) AS last_updated
SQL
}

mp_select_robocrys() {
    cat <<SQL
        $(mp_str material_id) AS material_id,
        $(mp_legacy_sql "ifNull(material_id, '')") AS legacy_material_id,
        $(mp_str formula_pretty) AS formula_pretty,
        $(mp_str chemsys) AS chemsys,
        toUInt32(ifNull(nsites, 0)) AS nsites,
        ifNull(symmetry.symbol, '') AS spacegroup_symbol,
        ifNull(symmetry.crystal_system, '') AS crystal_system,
        -- The prototype name arrives in mineral.type; mineral.name is null in every row of 2026.09.28.
        coalesce(condensed_structure.mineral.name, condensed_structure.mineral.type, '') AS mineral,
        toUInt8(ifNull(condensed_structure.dimensionality, 0)) AS dimensionality,
        $(mp_str description) AS description,
        $(mp_str robocrys_version) AS robocrys_version,
        ifNull(deprecated, false) AS deprecated,
        ifNull(last_updated, toDateTime64(0, 6, 'UTC')) AS last_updated,
        ifNull(builder_meta.license, '') AS license
SQL
}

mp_run() {
    local c
    for c in ${MP_COLLECTIONS:-$MP_ALL_COLLECTIONS}; do
        case "$c" in
            summary)              mp_load summary materials_project_summary "$(mp_select_summary)" ;;
            thermo)               mp_load thermo materials_project_thermo "$(mp_select_thermo)" ;;
            elasticity)           mp_load elasticity materials_project_elasticity "$(mp_select_elasticity)" ;;
            insertion-electrodes) mp_load insertion-electrodes materials_project_insertion_electrodes "$(mp_select_insertion_electrodes)" ;;
            robocrys)             mp_load robocrys materials_project_robocrys "$(mp_select_robocrys)" material_id ;;
            *) die "unknown collection: $c" ;;
        esac
    done
    log "done"
}
