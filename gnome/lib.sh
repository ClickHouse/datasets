# GNoME (Graph Networks for Materials Exploration), Google DeepMind: the public bucket
# gs://gdm_materials_discovery, read anonymously over https://storage.googleapis.com.
# License: CC BY-NC 4.0 - the bucket's LICENSE, shipped verbatim as LICENSE-gnome.txt.
#
#   gnome_data/stable_materials_summary.csv      151 MB, 554,054 materials, one row each
#   gnome_data/by_id.zip                         455 MB, one CIF per material, named <material_id>.CIF
#   gnome_data/stable_materials_r2scan.csv        22 MB, 139,541 r2SCAN recalculations
#   external_data/external_materials_summary.csv  6 MB, the MP/OQMD phases on the hull
#   external_data/mp_snapshot_summary.csv          3 MB, the Materials Project snapshot
#
# The 2.2 million "predicted" crystals of the paper's abstract were never released: the bucket holds
# the ones DFT confirmed (381 k on the hull at publication, 554 k after the 2024 updates). Not loaded:
# by_composition.zip and by_reduced_formula.zip (the same CIFs under other names),
# legacy_versions/ (earlier snapshots of these same files) and auxiliary_gnome_data/ (the supporting
# data of the A2C amorphous-to-crystalline paper, not crystals).
#
# Every CSV here has a leading unnamed index column, so they are read positionally with the header
# checked word for word first: CSVWithNames would fill a renamed column with defaults and say nothing.

GNOME_BUCKET="${GNOME_BUCKET:-gdm_materials_discovery}"
GNOME_UA='ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)'
GNOME_OBJECTS=(
    gnome_data/stable_materials_summary.csv
    gnome_data/by_id.zip
    gnome_data/stable_materials_r2scan.csv
    external_data/external_materials_summary.csv
    external_data/mp_snapshot_summary.csv
)

gnome_url() { echo "https://storage.googleapis.com/$GNOME_BUCKET/$1"; }

# gnome_manifest <out> -> object<TAB>generation<TAB>size<TAB>md5<TAB>updated for every object loaded
gnome_manifest() {
    local out="$1" o meta
    : > "$out"
    for o in "${GNOME_OBJECTS[@]}"; do
        meta="$(curl -fsS --retry 5 --retry-delay 10 --max-time 60 -A "$GNOME_UA" \
                "https://storage.googleapis.com/storage/v1/b/$GNOME_BUCKET/o/${o//\//%2F}")" \
            || die "no metadata for gs://$GNOME_BUCKET/$o"
        python3 -I -c '
import json, sys, datetime
m = json.loads(sys.stdin.read())
t = datetime.datetime.strptime(m["updated"][:19], "%Y-%m-%dT%H:%M:%S")
print(m["name"], m["generation"], m["size"], m["md5Hash"], t.strftime("%Y-%m-%d %H:%M:%S"), sep="\t")
' <<<"$meta" >> "$out" || die "unreadable metadata for $o"
    done
}

# gnome_get <object> <md5> -> local path; downloads and verifies against the bucket's MD5
gnome_get() {
    local o="$1" md5="$2" f="$WORK_DIR/dl/$(basename "$1")"
    fetch "$(gnome_url "$o")" "$f" >&2 || die "download failed: $o"
    local got
    got="$(python3 -I -c '
import base64, hashlib, sys
h = hashlib.md5()
with open(sys.argv[1], "rb") as f:
    for b in iter(lambda: f.read(1 << 20), b""):
        h.update(b)
print(base64.b64encode(h.digest()).decode())' "$f")"
    if [ "$got" != "$md5" ]; then
        rm -f "$f"
        die "$o: MD5 $got, the bucket says $md5"
    fi
    echo "$f"
}

# gnome_check_header <file> <expected header line>
gnome_check_header() {
    local h; h="$(head -1 "$1" | tr -d '\r')"
    [ "$h" = "$2" ] || die "$(basename "$1") has a new header: $h"
}

GNOME_SUMMARY_HEADER=',Composition,MaterialId,Reduced Formula,Elements,NSites,Volume,Density,Point Group,Space Group,Space Group Number,Crystal System,Uncorrected Energy,Corrected Energy,Formation Energy Per Atom,Decomposition Energy Per Atom,Dimensionality Cheon,Bandgap,Is Train,Decomposition Energy Per Atom All,Decomposition Energy Per Atom Relative,Decomposition Energy Per Atom MP,Decomposition Energy Per Atom MP OQMD,Data Directory'
GNOME_R2SCAN_HEADER=',Composition,MaterialId,Reduced Formula,Elements,NSites,Volume,Density,Point Group,Space Group,Space Group Number,Crystal System,Corrected Energy,Formation Energy Per Atom,Decomposition Energy Per Atom,Dimensionality Cheon,Bandgap,Is Train,Decomposition Energy Per Atom All,Decomposition Energy Per Atom Relative,Decomposition Energy Per Atom MP,Decomposition Energy Per Atom MP OQMD'
GNOME_HULL_HEADER=',Composition,MaterialId,Reduced Formula,Elements,NSites,Corrected Energy,Decomposition Energy Per Atom All,Decomposition Energy Per Atom MP'

# Elements are a Python list literal: "['S', 'Zr', 'Cs']".
GNOME_ELEMENTS="JSONExtract(replaceAll(elements_s, '''', '\"'), 'Array(String)')"

# Smoke tests only: GNOME_ID_PREFIX=00 keeps the materials whose id starts with it (1/256 of them).
gnome_id_filter() {
    if [ -n "${GNOME_ID_PREFIX:-}" ]; then
        printf "startsWith(%s, '%s')" "$1" "$GNOME_ID_PREFIX"
    else
        echo 1
    fi
}

gnome_run() {
    local force="${1:-0}" manifest="$WORK_DIR/manifest.tsv"
    gnome_manifest "$manifest"
    if [ "$force" != 1 ] && table_exists gnome_files; then
        local current
        current="$(ch_query "SELECT object, generation, size, md5, updated FROM \`$DB\`.gnome_files ORDER BY object FORMAT TSV")"
        if [ -n "$current" ] && [ "$current" = "$(LC_ALL=C sort "$manifest")" ]; then
            log "all ${#GNOME_OBJECTS[@]} objects unchanged since the last load; nothing to do"
            return 0
        fi
    fi
    [ -z "${GNOME_ID_PREFIX:-}" ] || warn "GNOME_ID_PREFIX=$GNOME_ID_PREFIX: loading a subset - never set this for a real load"

    declare -A F MD5 GEN SIZE UPD
    local o gen size md5 upd
    while IFS=$'\t' read -r o gen size md5 upd; do
        GEN[$o]="$gen"; SIZE[$o]="$size"; MD5[$o]="$md5"; UPD[$o]="$upd"
        F[$o]="$(gnome_get "$o" "$md5")" || exit 1
        [ -s "${F[$o]}" ] || die "no local copy of $o"
    done < "$manifest"
    local summary="${F[gnome_data/stable_materials_summary.csv]}" zip="${F[gnome_data/by_id.zip]}"
    local r2scan="${F[gnome_data/stable_materials_r2scan.csv]}"
    local ext="${F[external_data/external_materials_summary.csv]}" mps="${F[external_data/mp_snapshot_summary.csv]}"
    gnome_check_header "$summary" "$GNOME_SUMMARY_HEADER"
    gnome_check_header "$r2scan" "$GNOME_R2SCAN_HEADER"
    gnome_check_header "$ext" "$GNOME_HULL_HEADER"
    gnome_check_header "$mps" "$GNOME_HULL_HEADER"

    log "parsing the CIFs of by_id.zip"
    python3 -I "$DATASET_DIR/cif2json.py" "$zip" > "$WORK_DIR/structures.jsonl" 2> "$WORK_DIR/cif2json.log" \
        || die "cif2json failed: $(tail -3 "$WORK_DIR/cif2json.log")"
    local ncif; ncif="$(grep -oE '^cif2json: [0-9]+ structures' "$WORK_DIR/cif2json.log" | awk '{print $2}')"
    [ -n "$ncif" ] || die "cif2json reported no count"

    local csv_settings="SETTINGS input_format_csv_skip_first_lines = 1, max_memory_usage = 12000000000"
    # For counting rows only: the count reads one or three columns of files that have more.
    local count_settings="$csv_settings, input_format_csv_allow_variable_number_of_columns = 1"
    local s n src

    # gnome: the summary joined with the structures. INNER JOIN, then the counts are compared, so a
    # material missing from either side stops the load instead of disappearing.
    src="$(ch_local --query "SELECT count() FROM file('$summary', CSV, 'c1 String, c2 String, c3 String') WHERE $(gnome_id_filter c3) $count_settings")"
    local ncif_f
    ncif_f="$(ch_local --query "SELECT count() FROM file('$WORK_DIR/structures.jsonl', JSONEachRow, 'material_id String') WHERE $(gnome_id_filter material_id)")"
    [ "$src" = "$ncif_f" ] || die "the summary lists $src materials and by_id.zip holds $ncif_f structures"
    s="$(create_staging gnome)"
    ch_insert_local "$s" "
        SELECT
            m.material_id AS material_id, composition, formula,
            $GNOME_ELEMENTS AS elements, toUInt8(length(elements)) AS nelements,
            toUInt32(toFloat64(nsites_s)) AS nsites,
            toFloat64(volume_s) AS volume, toFloat64(density_s) AS density,
            point_group, spacegroup_symbol, toUInt16(spacegroup_s) AS spacegroup, crystal_system,
            toFloat64(energy_uncorrected_s) AS energy_uncorrected, toFloat64(energy_s) AS energy,
            energy / nsites AS energy_per_atom,
            toFloat64(formation_energy_s) AS formation_energy,
            toFloat64(decomposition_s) AS decomposition_energy,
            toFloat64(all_s) AS e_above_hull,
            toFloat64(mp_s) AS e_above_hull_mp,
            toFloat64(mp_oqmd_s) AS e_above_hull_mp_oqmd,
            dimensionality,
            toFloat64OrNull(band_gap_s) AS band_gap,
            if(is_train_s = '', NULL, is_train_s = 'True')::Nullable(Bool) AS is_train,
            data_directory,
            s.a AS a, s.b AS b, s.c AS c, s.alpha AS alpha, s.beta AS beta, s.gamma AS gamma,
            s.lattice AS lattice, s.species AS species, s.positions AS positions, s.cif AS cif
        FROM file('$WORK_DIR/structures.jsonl', JSONEachRow,
                  'material_id String, a Float64, b Float64, c Float64, alpha Float64, beta Float64, gamma Float64,
                   lattice Array(Array(Float64)), species Array(String), positions Array(Array(Float64)),
                   occupancies Array(Float64), cif String') AS s
        INNER JOIN file('$summary', CSV,
                  'idx String, composition String, material_id String, formula String, elements_s String, nsites_s String,
                   volume_s String, density_s String, point_group String, spacegroup_symbol String, spacegroup_s String,
                   crystal_system String, energy_uncorrected_s String, energy_s String, formation_energy_s String,
                   decomposition_s String, dimensionality String, band_gap_s String, is_train_s String, all_s String,
                   relative_s String, mp_s String, mp_oqmd_s String, data_directory String') AS m
            ON m.material_id = s.material_id
        WHERE $(gnome_id_filter m.material_id)
          -- The summary's atom count, the CIF's and its occupancies must agree, or the row is wrong.
          AND throwIf(length(s.species) != toUInt32(toFloat64(nsites_s))
                      OR arrayExists(x -> x != 1, s.occupancies), 'gnome: a CIF and the summary disagree about the atom count, or a site is partly occupied') = 0
        $csv_settings" || die "the gnome load failed"
    n="$(table_rows "$s")"
    [ "$n" = "$src" ] || die "gnome: staged $n of $src materials"
    log "gnome: $n materials staged"

    local sr; sr="$(create_staging gnome_r2scan)"
    ch_insert_local "$sr" "
        SELECT
            material_id, composition, formula,
            $GNOME_ELEMENTS AS elements, toUInt8(length(elements)) AS nelements,
            toUInt32(toFloat64(nsites_s)) AS nsites,
            toFloat64(volume_s) AS volume, toFloat64(density_s) AS density,
            point_group, spacegroup_symbol, toUInt16(spacegroup_s) AS spacegroup, crystal_system,
            toFloat64(energy_s) AS energy, energy / nsites AS energy_per_atom,
            toFloat64(formation_energy_s) AS formation_energy,
            toFloat64(decomposition_s) AS decomposition_energy,
            toFloat64(all_s) AS e_above_hull,
            toFloat64(mp_s) AS e_above_hull_mp,
            toFloat64(mp_oqmd_s) AS e_above_hull_mp_oqmd
        FROM file('$r2scan', CSV,
                  'idx String, composition String, material_id String, formula String, elements_s String, nsites_s String,
                   volume_s String, density_s String, point_group String, spacegroup_symbol String, spacegroup_s String,
                   crystal_system String, energy_s String, formation_energy_s String, decomposition_s String,
                   dimensionality String, band_gap_s String, is_train_s String, all_s String, relative_s String,
                   mp_s String, mp_oqmd_s String')
        WHERE $(gnome_id_filter material_id)
        $csv_settings" || die "the r2scan load failed"
    local nr srcr
    srcr="$(ch_local --query "SELECT count() FROM file('$r2scan', CSV, 'c1 String, c2 String, c3 String') WHERE $(gnome_id_filter c3) $count_settings")"
    nr="$(table_rows "$sr")"
    [ "$nr" = "$srcr" ] || die "gnome_r2scan: staged $nr of $srcr rows"

    local sh; sh="$(create_staging gnome_hull_references)"
    local which f
    for which in external mp_snapshot; do
        [ "$which" = external ] && f="$ext" || f="$mps"
        ch_insert_local "$sh" "
            SELECT
                '$which' AS source, material_id, composition, formula,
                $GNOME_ELEMENTS AS elements, toUInt8(length(elements)) AS nelements,
                toUInt32(toFloat64(nsites_s)) AS nsites,
                toFloat64(energy_s) AS energy, energy / nsites AS energy_per_atom,
                toFloat64(all_s) AS e_above_hull, toFloat64(mp_s) AS e_above_hull_mp
            FROM file('$f', CSV, 'idx String, composition String, material_id String, formula String, elements_s String,
                                  nsites_s String, energy_s String, all_s String, mp_s String')
            $csv_settings" || die "the $which hull references failed"
    done
    local nh srch
    srch="$(ch_local --query "SELECT (SELECT count() FROM file('$ext', CSV, 'c1 String')) + (SELECT count() FROM file('$mps', CSV, 'c1 String')) $count_settings")"
    nh="$(table_rows "$sh")"
    [ "$nh" = "$srch" ] || die "gnome_hull_references: staged $nh of $srch rows"

    # The ledger, staged with the tables and swapped last.
    local sf; sf="$(create_staging gnome_files)"
    local rows target
    for o in "${GNOME_OBJECTS[@]}"; do
        case "$o" in
            gnome_data/stable_materials_summary.csv) target=gnome; rows="$n" ;;
            gnome_data/by_id.zip) target=gnome; rows="$ncif" ;;
            gnome_data/stable_materials_r2scan.csv) target=gnome_r2scan; rows="$nr" ;;
            external_data/*) target=gnome_hull_references
                rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$sh\` WHERE source = '$([ "$o" = external_data/external_materials_summary.csv ] && echo external || echo mp_snapshot)'")" ;;
        esac
        ch_query "INSERT INTO \`$DB\`.\`$sf\` VALUES ('$o', ${GEN[$o]}, ${SIZE[$o]}, '${MD5[$o]}', '${UPD[$o]}', '$target', $rows, now())"
    done
    replace_from_staging gnome "$s"
    replace_from_staging gnome_r2scan "$sr"
    replace_from_staging gnome_hull_references "$sh"
    replace_from_staging gnome_files "$sf"
    rm -f "$WORK_DIR/structures.jsonl"
    log "done: $n materials, $nr r2SCAN rows, $nh hull references"
}
