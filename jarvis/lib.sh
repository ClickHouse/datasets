# JARVIS (Joint Automated Repository for Various Integrated Simulations), NIST's materials-design
# databases: https://jarvis.nist.gov. The datasets are published on figshare, one article per
# dataset and one file per release, and jarvis-tools (jarvis.db.figshare) downloads them from
# https://ndownloader.figshare.com/files/<id>. That is the route used here, with the collection's
# ordinary descriptive User-Agent; on 2026-11-29 figshare answered every request with a 302 to its
# R2 storage and a 200 (on 2026-11-11 it had refused the same User-Agent with 403).
#
# Eight datasets, all NIST's own and all CC BY 4.0, into seven tables:
#
#   jarvis_dft          dft_3d (93,902) + dft_2d (1,103)     the main JARVIS-DFT database
#   jarvis_ff           jff (2,538)                          classical force fields vs DFT
#   jarvis_supercon     supercon_3d (1,058) + supercon_2d (161)  electron-phonon Tc
#   jarvis_vacancies    vacancydb (464)
#   jarvis_surfaces     surfacedb (607)
#   jarvis_interfaces   interfacedb (593)
#   jarvis_qe_tb        qe_tb (829,576)                      QE energies/forces for tight binding
#
# A table is a unit: when the newest figshare file of any of its datasets changes, the table is
# rebuilt from all of them in a staging table, its count held to the files' record counts, and
# swapped in. About 400 MB of zips in all (qe_tb is 237 MB of them); a full load is minutes.
#
# The files are JSON arrays written by Python, and Python writes NaN and Infinity as bare tokens,
# which are not JSON: 1,447 NaNs in dft_3d, inside arrays, and 210 records of qe_tb whose formula
# a pandas round trip turned into a float - sodium nitride "NaN" became NaN and indium fluoride
# "InF" became Infinity. ClickHouse's JSON functions return defaults for an invalid document, so
# 179 dft_3d records came out with no jid at all. The two formulas are put back as strings and
# every other bare NaN/Infinity becomes null before any field is read.
#
# Smoke tests: JARVIS_TABLES="jarvis_ff jarvis_surfaces" loads only those; JARVIS_LIMIT=<n> loads
# n records of each file, skips the count check and writes no ledger row. JARVIS_FORCE=1 reloads.

JARVIS_UA="ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)"
JARVIS_ALL_TABLES="jarvis_dft jarvis_ff jarvis_supercon jarvis_vacancies jarvis_surfaces jarvis_interfaces jarvis_qe_tb"

# table|dataset|figshare article|file name regex
jarvis_sources() {
    cat <<'EOF'
jarvis_dft|dft_3d|6815699|^jdft_3d-.*\.json\.zip$
jarvis_dft|dft_2d|6815705|^d2-.*\.json\.zip$
jarvis_ff|jff|14213522|^jff-.*\.json\.zip$
jarvis_supercon|supercon_3d|21370572|^jarvis_epc_data_figshare_.*\.json\.zip$
jarvis_supercon|supercon_2d|21370572|^jarvis_epc_data_2d\.json\.zip$
jarvis_vacancies|vacancydb|23000573|^vacancydb\.json\.zip$
jarvis_surfaces|surfacedb|25832614|^surface_db_dd\.json\.zip$
jarvis_interfaces|interfacedb|25832614|^interface_db_dd\.json\.zip$
jarvis_qe_tb|qe_tb|15127788|^jqe_tb_folder\.json\.zip$
EOF
}

# SQL: the records of a JARVIS JSON file, one String `j` per record, made valid JSON.
jarvis_records() {
    echo "(SELECT replaceRegexpAll(
                  replaceRegexpAll(replaceRegexpAll(json, '\"formula\": NaN\\\\b', '\"formula\": \"NaN\"'),
                                   '\"formula\": Infinity\\\\b', '\"formula\": \"InF\"'),
                  '([:,\\\\[]\\\\s*)(?:NaN|-?Infinity)\\\\b', '\\\\1null') AS j
           FROM file('$1', JSONAsString))"
}
# SQL fragments over `j`. A number may arrive as a number, a quoted number, 'na' or null.
jn()  { echo "toFloat64OrNull(trim(BOTH '\"' FROM JSONExtractRaw(j, $1)))"; }
ju()  { echo "toUInt32OrNull(trim(BOTH '\"' FROM JSONExtractRaw(j, $1)))"; }
js()  { echo "JSONExtractString(j, $1)"; }
jfa() { echo "arrayMap(x -> ifNull(x, nan), JSONExtract(j, $1, 'Array(Nullable(Float64))'))"; }
jfm() { echo "arrayMap(r -> arrayMap(x -> ifNull(x, nan), r), JSONExtract(j, $1, 'Array(Array(Nullable(Float64)))'))"; }
jsa() { echo "JSONExtract(j, $1, 'Array(String)')"; }
# The structure columns of a JARVIS Atoms object under key $1, with an optional column prefix $2.
jatoms() {
    echo "$(jfm "'$1', 'lattice_mat'") AS ${2:-}lattice_mat,
          $(jfm "'$1', 'coords'") AS ${2:-}coords,
          $(jsa "'$1', 'elements'") AS ${2:-}site_elements"
}
jcart() { echo "JSONExtractBool(j, '$1', 'cartesian') AS cartesian"; }
jelements() { echo "arraySort(arrayDistinct($(jsa "'$1', 'elements'")))"; }

jarvis_select() {
    local table="$1" dataset="$2"
    case "$table" in
    jarvis_dft) cat <<SQL
        '$dataset' AS dataset,
        $(js "'jid'") AS jid, $(js "'formula'") AS formula, $(jelements atoms) AS elements,
        toUInt32(ifNull($(ju "'nat'"), 0)) AS nat,
        toUInt16(ifNull($(ju "'spg_number'"), 0)) AS spg_number, $(js "'spg_symbol'") AS spg_symbol,
        $(js "'crys'") AS crys, if($(js "'dimensionality'") = 'na', '', $(js "'dimensionality'")) AS dimensionality,
        $(js "'typ'") AS typ, $(js "'func'") AS func, ifNull($(jn "'density'"), nan) AS density,
        $(js "'reference'") AS reference, $(js "'icsd'") AS icsd,
        $(jatoms atoms), $(jcart atoms),
        $(jfa "'atoms', 'abc'") AS abc, $(jfa "'atoms', 'angles'") AS angles,
        $(jn "'formation_energy_peratom'") AS formation_energy_peratom,
        $(jn "'optb88vdw_total_energy'") AS optb88vdw_total_energy,
        $(jn "'ehull'") AS ehull, $(jn "'exfoliation_energy'") AS exfoliation_energy,
        $(jn "'optb88vdw_bandgap'") AS optb88vdw_bandgap, $(jn "'mbj_bandgap'") AS mbj_bandgap,
        $(jn "'hse_gap'") AS hse_gap, $(jn "'spillage'") AS spillage, $(jn "'slme'") AS slme,
        $(jn "'avg_elec_mass'") AS avg_elec_mass, $(jn "'avg_hole_mass'") AS avg_hole_mass,
        $(jfa "'effective_masses_300K', 'p'") AS effective_masses_p,
        $(jfa "'effective_masses_300K', 'n'") AS effective_masses_n,
        $(jn "'magmom_oszicar'") AS magmom_oszicar, $(jn "'magmom_outcar'") AS magmom_outcar,
        $(jn "'epsx'") AS epsx, $(jn "'epsy'") AS epsy, $(jn "'epsz'") AS epsz,
        $(jn "'mepsx'") AS mepsx, $(jn "'mepsy'") AS mepsy, $(jn "'mepsz'") AS mepsz,
        $(jn "'bulk_modulus_kv'") AS bulk_modulus_kv, $(jn "'shear_modulus_gv'") AS shear_modulus_gv,
        $(jn "'poisson'") AS poisson,
        $(jfm "'elastic_tensor'") AS elastic_tensor, $(jfa "'modes'") AS modes,
        $(jn "'dfpt_piezo_max_eij'") AS dfpt_piezo_max_eij, $(jn "'dfpt_piezo_max_dij'") AS dfpt_piezo_max_dij,
        $(jn "'dfpt_piezo_max_dielectric'") AS dfpt_piezo_max_dielectric,
        $(jn "'dfpt_piezo_max_dielectric_electronic'") AS dfpt_piezo_max_dielectric_electronic,
        $(jn "'dfpt_piezo_max_dielectric_ionic'") AS dfpt_piezo_max_dielectric_ionic,
        $(jn "'max_ir_mode'") AS max_ir_mode, $(jn "'min_ir_mode'") AS min_ir_mode,
        $(jn "'max_efg'") AS max_efg, JSONExtract(j, 'efg', 'Array(Array(String))') AS efg,
        $(jn "'n-Seebeck'") AS n_seebeck, $(jn "'p-Seebeck'") AS p_seebeck,
        $(jn "'n-powerfact'") AS n_powerfact, $(jn "'p-powerfact'") AS p_powerfact,
        $(jn "'ncond'") AS ncond, $(jn "'pcond'") AS pcond, $(jn "'nkappa'") AS nkappa, $(jn "'pkappa'") AS pkappa,
        $(jn "'Tc_supercon'") AS tc_supercon,
        $(ju "'kpoint_length_unit'") AS kpoint_length_unit, $(ju "'encut'") AS encut,
        $(jn "'maxdiff_mesh'") AS maxdiff_mesh, $(jn "'maxdiff_bz'") AS maxdiff_bz,
        $(jsa "'raw_files'") AS raw_files,
        extract($(js "'xml_data_link'"), 'href=([^ >]+)') AS xml_url
SQL
    ;;
    jarvis_ff) cat <<SQL
        $(js "'jid'") AS jid, $(js "'func'") AS potential, $(js "'formula'") AS formula,
        $(jelements final_str) AS elements, $(js "'spg'") AS spg_symbol, $(js "'ref'") AS reference,
        -- Not the top-level kv: in jff-7-24-2021 it is a copy of gv (Pb: kv = gv = 5.794 GPa, while
        -- the tensor's Voigt bulk modulus is 39.16). The tensor-derived values are the right ones.
        $(jn "'elastic_tensor_data', 'voigt_bulk_modulus'") AS bulk_modulus_kv,
        $(jn "'elastic_tensor_data', 'voigt_shear_modulus'") AS shear_modulus_gv,
        $(jn "'elastic_tensor_data', 'reuss_bulk_modulus'") AS bulk_modulus_reuss,
        $(jn "'elastic_tensor_data', 'reuss_shear_modulus'") AS shear_modulus_reuss,
        $(jn "'elastic_tensor_data', 'poisson_ratio'") AS poisson_ratio,
        $(jn "'elastic_tensor_data', 'universal_ansiotropy_ratio'") AS universal_anisotropy,
        $(jfm "'elastic_tensor_data', 'raw_et_tensor'") AS elastic_tensor,
        $(jsa "'vac_dat'") AS vacancy_data, $(jsa "'surf_dat'") AS surface_data,
        $(js "'phon_dat'") = 'Available' AS phonons_available,
        $(jatoms final_str), $(jcart final_str),
        $(jfm "'atoms', 'lattice_mat'") AS initial_lattice_mat, $(jfm "'atoms', 'coords'") AS initial_coords
SQL
    ;;
    jarvis_supercon) cat <<SQL
        '$dataset' AS dataset,
        $(js "'jid'") AS jid, $(js "'formula'") AS formula, $(jelements atoms) AS elements,
        CAST($(ju "'spg_number'") AS Nullable(UInt16)) AS spg_number,
        $(jn "'formation_energy_peratom'") AS formation_energy_peratom,
        ifNull($(jn "'Tc'"), nan) AS tc, ifNull($(jn "'lamb'"), nan) AS lambda, ifNull($(jn "'wlog'"), nan) AS wlog,
        $(js "'stability'") AS stability, $(js "'press'") AS pressure,
        $(jfa "'a2F'") AS a2f, $(jfa "'a2F_original_x'") AS a2f_original_x, $(jfa "'a2F_original_y'") AS a2f_original_y,
        $(jatoms atoms), $(jcart atoms)
SQL
    ;;
    jarvis_vacancies) cat <<SQL
        $(js "'id'") AS id, $(js "'jid'") AS jid, $(js "'bulk_formula'") AS bulk_formula,
        $(js "'symbol'") AS element, $(js "'wycoff'") AS wyckoff, $(js "'material_type'") AS material_type,
        ifNull($(jn "'ef'"), nan) AS formation_energy, ifNull($(jn "'bulk_energy'"), nan) AS bulk_energy,
        ifNull($(jn "'defective_energy'"), nan) AS defective_energy, ifNull($(jn "'chem_pot'"), nan) AS chemical_potential,
        $(jsa "'ff_vac'") AS ff_vacancy,
        $(jatoms bulk_atoms bulk_), $(jatoms defective_atoms defective_)
SQL
    ;;
    jarvis_surfaces) cat <<SQL
        $(js "'name'") AS name, extract(name, '(JVASP-[0-9]+)') AS jid,
        arrayMap(x -> toInt8(x), splitByChar('_', extract(name, '_miller_(-?[0-9]+_-?[0-9]+_-?[0-9]+)'))) AS miller,
        toUInt16OrZero(extract(name, '_thickness_([0-9]+)')) AS thickness,
        extract(name, '_thickness_[0-9]+_(.+)\$') AS method,
        $(js "'formula'") AS formula,
        ifNull($(jn "'surf_en'"), nan) AS surface_energy, ifNull($(jn "'final_energy'"), nan) AS final_energy,
        ifNull($(jn "'efermi'"), nan) AS efermi, ifNull($(jn "'avg_max'"), nan) AS vacuum_level,
        vacuum_level - efermi AS work_function,
        ifNull($(jn "'scf_cbm'"), nan) AS scf_cbm, ifNull($(jn "'scf_vbm'"), nan) AS scf_vbm,
        ifNull($(jn "'surf_cbm'"), nan) AS surf_cbm, ifNull($(jn "'surf_vbm'"), nan) AS surf_vbm,
        $(jfa "'phi'") AS potential_profile,
        $(jatoms final_atoms), $(jcart final_atoms)
SQL
    ;;
    jarvis_interfaces) cat <<SQL
        $(js "'jid'") AS name,
        -- 154 names occur twice in interfacedb, as two calculations with different energies.
        toUInt32(rowNumberInAllBlocks()) AS record_index,
        extract(name, '^Interface-(JVASP-[0-9]+)_') AS film_jid,
        extract(name, '^Interface-JVASP-[0-9]+_(JVASP-[0-9]+)_') AS substrate_jid,
        arrayMap(x -> toInt8(x), splitByChar('_', extract(name, '_film_miller_(-?[0-9]+_-?[0-9]+_-?[0-9]+)'))) AS film_miller,
        arrayMap(x -> toInt8(x), splitByChar('_', extract(name, '_sub_miller_(-?[0-9]+_-?[0-9]+_-?[0-9]+)'))) AS substrate_miller,
        ifNull($(jn "'final_energy'"), nan) AS final_energy,
        ifNull($(jn "'optb88vdw_bandgap'"), nan) AS optb88vdw_bandgap,
        ifNull($(jn "'optb88vdw_cbm'"), nan) AS optb88vdw_cbm, ifNull($(jn "'optb88vdw_vbm'"), nan) AS optb88vdw_vbm,
        $(jn "'offset'") AS band_offset, JSONExtractRaw(j, 'offset') AS offset_raw,
        $(jatoms atoms), $(jcart atoms)
SQL
    ;;
    jarvis_qe_tb) cat <<SQL
        $(js "'jid'") AS jid, $(js "'formula'") AS formula, $(jelements atoms) AS elements,
        toUInt32(ifNull($(ju "'natoms'"), 0)) AS natoms,
        ifNull($(jn "'energy_per_atom'"), nan) AS energy_per_atom, ifNull($(jn "'final_energy'"), nan) AS final_energy,
        $(jn "'f_enp'") AS formation_energy_per_atom, $(jn "'indir_gap'") AS indirect_gap,
        $(js "'spacegroup_symbol'") AS spacegroup_symbol,
        toUInt16(ifNull($(ju "'spacegroup_number'"), 0)) AS spacegroup_number,
        $(js "'crystal_system'") AS crystal_system,
        $(jfm "'forces'") AS forces, $(jfm "'stress'") AS stress,
        $(jatoms atoms), $(jcart atoms),
        trim(BOTH '''' FROM $(js "'source_folder'")) AS source_folder
SQL
    ;;
    *) die "no select for $table" ;;
    esac
}

# jarvis_fetch <file id> <url> <md5> -> path of the unpacked JSON file
jarvis_fetch() {
    local id="$1" url="$2" md5="$3" dir="$WORK_DIR/src/$1" code got
    mkdir -p "$dir"
    if [ ! -s "$dir/file.zip" ] || [ "$(md5sum < "$dir/file.zip" | cut -c1-32)" != "$md5" ]; then
        code="$(curl -sS -L -A "$JARVIS_UA" --retry 3 --retry-delay 10 -o "$dir/file.zip.part" -w '%{http_code}' "$url")" || code="${code:-000}"
        [ "$code" = 200 ] || { rm -f "$dir/file.zip.part"; die "figshare answered HTTP $code for $url"; }
        mv -f "$dir/file.zip.part" "$dir/file.zip"
    fi
    got="$(md5sum < "$dir/file.zip" | cut -c1-32)"
    [ -z "$md5" ] || [ "$got" = "$md5" ] || die "file $id: md5 $got, figshare says $md5"
    rm -rf "$dir/x"; mkdir -p "$dir/x"
    unzip -q -o "$dir/file.zip" -d "$dir/x" || die "file $id: could not unzip"
    # One JSON file per zip, sometimes alongside a __MACOSX folder.
    find "$dir/x" -name '*.json' -not -path '*__MACOSX*' -type f > "$dir/json.list"
    [ "$(wc -l < "$dir/json.list")" = 1 ] || die "file $id: expected one JSON file in the zip"
    cat "$dir/json.list"
}

# jarvis_load_table <table>
jarvis_load_table() {
    local table="$1" line t ds art re pick id name size md5 url changed=0 last s n expected=0 path cnt
    local -a units=()
    while IFS='|' read -r t ds art re; do
        [ "$t" = "$table" ] || continue
        pick="$(python3 -I "$DATASET_DIR/figshare_pick.py" "$art" "$re")" || die "$ds: could not read figshare article $art"
        IFS=$'\t' read -r id name size md5 url <<<"$pick"
        last="$(ch_query "SELECT file_id FROM \`$DB\`.jarvis_releases WHERE dataset = '$ds' ORDER BY loaded_at DESC LIMIT 1")"
        [ "$last" = "$id" ] || changed=1
        units+=("$ds|$art|$id|$name|$size|$md5|$url")
    done < <(jarvis_sources)
    [ "${#units[@]}" -gt 0 ] || die "$table: no sources"
    if [ "$changed" = 0 ] && [ "${JARVIS_FORCE:-0}" != 1 ] && [ -z "${JARVIS_LIMIT:-}" ] && [ "$(table_rows "$table")" -gt 0 ]; then
        log "$table: unchanged on figshare; nothing to do"
        return 0
    fi
    s="$(create_staging "$table")"
    local -a ledger=()
    for line in "${units[@]}"; do
        IFS='|' read -r ds art id name size md5 url <<<"$line"
        log "$table: $ds from figshare file $id ($name, $(numfmt --to=iec "$size"))"
        path="$(jarvis_fetch "$id" "$url" "$md5")"
        cnt="$(ch_local --query "SELECT count() FROM file('$path', JSONAsString)")" || die "$ds: could not count records"
        [ "$cnt" -gt 0 ] || die "$ds: the file has no records"
        # Read in file order, single-threaded, so that record_index is the position in the file.
        ch_insert_local "$s" "SELECT $(jarvis_select "$table" "$ds") FROM $(jarvis_records "$path")${JARVIS_LIMIT:+ LIMIT $JARVIS_LIMIT}" \
                --input_format_parallel_parsing=0 --max_threads=1 \
            || die "$ds: the load failed"
        expected=$((expected + cnt))
        ledger+=("('$ds', '$table', $art, $id, '$name', '$md5', $size, $cnt)")
        rm -rf "$WORK_DIR/src/$id/x"
    done
    n="$(table_rows "$s")"
    if [ -n "${JARVIS_LIMIT:-}" ]; then
        replace_from_staging "$table" "$s"
        log "$table: smoke test, $n rows (JARVIS_LIMIT=$JARVIS_LIMIT); no ledger row written"
        return 0
    fi
    [ "$n" = "$expected" ] || die "$table: staged $n rows, the files hold $expected records"
    replace_from_staging "$table" "$s"
    ch_query "INSERT INTO \`$DB\`.jarvis_releases (dataset, table_name, article_id, file_id, file_name, md5, bytes, rows)
              VALUES $(IFS=,; echo "${ledger[*]}")"
    log "$table: $n rows"
}

jarvis_run() {
    local t
    for t in ${JARVIS_TABLES:-$JARVIS_ALL_TABLES}; do
        jarvis_load_table "$t"
    done
    rm -rf "$WORK_DIR/src"
    log "done"
}
