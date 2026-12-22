#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# Loads the MICrONS tables: synapses and connections (CAVE v1300), nuclei, functional units with their digital twin responses, skeletons, and the synapses of the other three volumes.
#
# Row counts are line counts of the files and shapes of the arrays, read 2026-12-22.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$REPO_ROOT/lib/connectome.sh"
ensure_prereqs clickhouse curl python3
create_tables

S3=https://bossdb-open-data.s3.amazonaws.com/iarpa_microns
M=$S3/minnie; EX=$M/minnie65/synapse_graph/cave_exports/v1300
csv() { printf "s3('%s', NOSIGN, '%s', '%s')" "$1" "${3:-CSV}" "$2"; }

cx_load microns_synapses 337312429 "
    SELECT id, pre_root_id, post_root_id, pre_supervoxel_id, post_supervoxel_id, toUInt32(sz) AS size,
        toUInt32(ax) AS pre_x, toUInt32(ay) AS pre_y, toUInt32(az) AS pre_z, toUInt32(cx) AS x, toUInt32(cy) AS y, toUInt32(cz) AS z,
        toUInt32(bx) AS post_x, toUInt32(by_) AS post_y, toUInt32(bz) AS post_z
    FROM $(csv $EX/synapses_pni_2_v1_filtered_view.csv.gz 'id UInt64, ax Float64, ay Float64, az Float64, cx Float64, cy Float64, cz Float64, bx Float64, by_ Float64, bz Float64, sz Float64, pre_supervoxel_id UInt64, pre_root_id UInt64, post_supervoxel_id UInt64, post_root_id UInt64')"

CONN="$(csv $EX/connections_with_nuclei.csv.gz 'pre_root_id UInt64, post_root_id UInt64, synapses UInt32, sz Float64, pre_nucleus_id Int32, post_nucleus_id Int32')"
cx_load microns_connections 303245723 "SELECT pre_root_id, post_root_id, synapses, toUInt64(sz) AS size, pre_nucleus_id, post_nucleus_id FROM $CONN"

# The V1 column file numbers its rows with ids of its own, so it joins by position: 2,202 of its 2,204
# cells are nuclei of the table. In the other two files the id is the nucleus id.
POS='x UInt32, y UInt32, z UInt32'
for f in nucleus_detection/nucleus_detection_v0 cell_types/nucleus_neuron_svm cell_types/allen_soma_ei_class_model_v1 cell_types/allen_visp_column_soma_coarse_types_v1; do
    fetch "$M/minnie65/$f.csv" "$WORK_DIR/$(basename "$f").csv" || die "no $f"
done
loc() { printf "file('%s/%s.csv', CSV, '%s')" "$WORK_DIR" "$1" "$2"; }
cx_load microns_nuclei "$(wc -l < "$WORK_DIR/nucleus_detection_v0.csv")" "
    SELECT n.id AS nucleus_id, n.x AS x, n.y AS y, n.z AS z, n.volume AS volume, n.sv AS supervoxel_id, n.root AS root_id_v117,
        if(s.t = '', NULL, s.t = 'neuron') AS is_neuron, e.t AS soma_class, replaceOne(c.k, 'aibs_coarse_', '') AS column_class
    FROM $(loc nucleus_detection_v0 "id UInt32, valid String, sv UInt64, root UInt64, $POS, volume Float32") AS n
    LEFT JOIN $(loc nucleus_neuron_svm "id UInt32, valid String, sv UInt64, root UInt64, $POS, k String, t String") AS s ON s.id = n.id
    LEFT JOIN $(loc allen_soma_ei_class_model_v1 "id UInt32, valid String, k String, t String, $POS") AS e ON e.id = n.id
    LEFT JOIN $(loc allen_visp_column_soma_coarse_types_v1 "id UInt32, valid String, k String, t String, $POS") AS c ON c.x = n.x AND c.y = n.y AND c.z = n.z"

fetch "$M/functional_coregistration/func_unit_em_match_release.csv" "$WORK_DIR/coreg.csv" || die "no coregistration"
cx_load microns_coregistration "$(wc -l < "$WORK_DIR/coreg.csv")" "
    SELECT id, session, scan_idx, unit_id, x, y, z, supervoxel_id, root_id_v117
    FROM file('$WORK_DIR/coreg.csv', CSV, 'id UInt32, valid String, $POS, session UInt8, scan_idx UInt8, unit_id UInt32, supervoxel_id UInt64, root_id_v117 UInt64')"

# The digital twin: NumPy arrays whose rows are the rows of a units.csv beside them. The five units.csv
# must be the same list in the same order, and are compared; then a row number is the join key.
T="$M/functional_data/digital_twin_properties/v2"
for f in anatomy performance ori_dir_tuning readout responses; do fetch "$T/$f/units.csv" "$WORK_DIR/$f.csv" || die "no $f/units.csv"; done
[ "$(for f in anatomy performance ori_dir_tuning readout responses; do cut -d, -f1-3 "$WORK_DIR/$f.csv" | md5sum; done | sort -u | wc -l)" = 1 ] \
    || die "the units.csv files of the digital twin do not list the same units in the same order"
for f in readout_weights readout_locations; do fetch "$T/readout/$f.npy" "$WORK_DIR/$f.npy" || die "no $f"; done
rows() { printf "(SELECT rowNumberInAllBlocks() AS n, * FROM file('%s/%s', %s))" "$WORK_DIR" "$1" "$2"; }
ONE=(--max_threads 1 --input_format_parallel_parsing 0)
U='session UInt8, scan_idx UInt8, unit_id UInt32'
cx_load microns_units 104171 "
    SELECT a.session AS session, a.scan_idx AS scan_idx, a.unit_id AS unit_id, a.unit_x AS x, a.unit_y AS y, a.unit_z AS z, a.brain_area AS brain_area, a.field AS field,
        p.cc_abs AS cc_abs, p.cc_max AS cc_max, p.cc_norm AS cc_norm, o.OSI AS osi, o.DSI AS dsi, o.gOSI AS gosi, o.gDSI AS gdsi, o.pref_ori AS pref_ori, o.pref_dir AS pref_dir,
        l.array[1] AS readout_x, l.array[2] AS readout_y, w.array AS readout_weights
    FROM $(rows anatomy.csv "CSVWithNames, '$U, unit_x Float32, unit_y Float32, unit_z Float32, brain_area String, field UInt8'") AS a
    INNER JOIN $(rows performance.csv "CSVWithNames, '$U, cc_abs Float32, cc_max Float32, cc_norm Float32'") AS p ON p.n = a.n
    INNER JOIN $(rows ori_dir_tuning.csv "CSVWithNames, '$U, OSI Float32, DSI Float32, gOSI Float32, gDSI Float32, pref_ori Float32, pref_dir Float32'") AS o ON o.n = a.n
    INNER JOIN $(rows readout_locations.npy "Npy, 'array Array(Float32)'") AS l ON l.n = a.n
    INNER JOIN $(rows readout_weights.npy "Npy, 'array Array(Float32)'") AS w ON w.n = a.n" "${ONE[@]}"

# 31 GB of float32 in row order and 2.8 GB of frames: cut into rows by hand, which needs no memory and
# cannot reorder. The first 128 bytes are the NumPy header, checked.
npy_rows() { # npy_rows <url> <shape> <bytes per row> -> RowBinary (row UInt32, String)
    curl -sSf --retry 5 "$1" | python3 -I -c '
import sys
i, o, shape, n = sys.stdin.buffer, sys.stdout.buffer, sys.argv[1], int(sys.argv[2])
h = i.read(128)
assert h[:6] == b"\x93NUMPY" and shape.encode() in h and b"\x27fortran_order\x27: False" in h, h
v = b""; k = n
while k > 127: v += bytes([k & 127 | 128]); k >>= 7
v += bytes([k]); r = 0
while True:
    b = i.read(n)
    if not b: break
    assert len(b) == n, "the array ends inside a row"
    o.write(r.to_bytes(4, "little") + v + b); r += 1' "$2" "$3"; }
RB=(--input-format RowBinary --structure 'n UInt32, b String' --max_block_size 256 --min_insert_block_size_rows 1024 --min_insert_block_size_bytes 268435456)
cx_piped() { # cx_piped <table> <rows> <query> <url> <shape> <bytes>
    local t="$1" n s; n="$(table_rows "$t")"
    if [ -n "${CX_ONLY:-}" ] && ! grep -qw -- "$t" <<<"$CX_ONLY"; then return 0; fi
    [ "$n" != "$2" ] || { log "$t: already loaded, $n rows"; return 0; }
    cx_pack "$t"; s="$(create_staging "$t")"; log "$t: loading $2 rows"
    CH_INSERT_ARGS=("${CX_INSERT_ARGS[@]}")
    npy_rows "$4" "$5" "$6" | ch_insert_local "$s" "$3" "${RB[@]}" || die "$t: the load failed"
    n="$(table_rows "$s")"; [ "$n" = "$2" ] || die "$t: staged $n rows, the array has $2"
    replace_from_staging "$t" "$s"; log "$t: $n rows"
}
cx_piped microns_stimulus 75000 "SELECT n AS frame, b AS image FROM table" "$T/responses/stimulus.npy" '(75000, 144, 256)' 36864
cx_piped microns_unit_responses 104171 "
    SELECT u.session AS session, u.scan_idx AS scan_idx, u.unit_id AS unit_id, reinterpret(t.b, 'Array(Float32)') AS responses
    FROM table AS t INNER JOIN (SELECT toUInt32(rowNumberInAllBlocks()) AS n, * FROM file('$WORK_DIR/responses.csv', CSVWithNames, '$U') SETTINGS max_threads = 1) AS u ON u.n = t.n" \
    "$T/responses/responses.npy" '(104171, 75000)' 300000

# Skeletons: 76,980 SWC files and as many JSON records, read straight from the bucket. The names are
# <root id>_<nucleus id>; s3() lists and reads them in parallel.
SK="$M/minnie65/skeletons/v661"
SKN="toUInt64(extract(_file, '^([0-9]+)_')) AS root_id, toUInt32(extract(_file, '^[0-9]+_([0-9]+)')) AS nucleus_id"
SKO=(--max_threads 32)
cx_load microns_skeletons 76980 "
    SELECT $SKN, JSONExtractUInt(line, 'supervoxel_id') AS supervoxel_id,
        JSONExtract(line, 'soma_location', 'Array(Float32)')[1] AS soma_x, JSONExtract(line, 'soma_location', 'Array(Float32)')[2] AS soma_y,
        JSONExtract(line, 'soma_location', 'Array(Float32)')[3] AS soma_z,
        toFloat32(JSONExtractFloat(line, 'total_skeleton_path_length')) AS path_length, toFloat32(JSONExtractFloat(line, 'axon_length')) AS axon_length,
        toFloat32(JSONExtractFloat(line, 'basal_length')) AS basal_length, toFloat32(JSONExtractFloat(line, 'apical_length')) AS apical_length,
        JSONExtractString(line, 'status_axon') AS status_axon, JSONExtractString(line, 'status_dendrite') AS status_dendrite,
        JSONExtractString(line, 'tracing_pipeline') AS pipeline, line AS doc
    FROM $(csv "$SK/metadata_json/*.json" 'line String' LineAsString)" "${SKO[@]}"
cx_load microns_skeleton_nodes 135827393 "
    SELECT $SKN, node, type, x, y, z, radius, parent
    FROM $(csv "$SK/skeletons/*.swc" 'node UInt32, type UInt8, x Float32, y Float32, z Float32, radius Float32, parent Int32' CustomSeparated)" "${SKO[@]}" --format_custom_field_delimiter ' ' --format_custom_escaping_rule Escaped

# The other three volumes, one table. Ids and sizes are written as floats in the two edge lists.
L23=https://zenodo.org/api/records/7510511/files/221206_pni_synapses_v185.csv/content
fetch "$L23" "$WORK_DIR/layer23.csv" || die "no layer 2/3 synapses"
edges() { # edges <volume> <file> <structure>
    printf "SELECT '%s' AS volume, toUInt64(cleft_segid) AS id, toUInt64(presyn_segid) AS pre_segment_id, toUInt64(postsyn_segid) AS post_segment_id, toUInt32(size) AS size,
        toUInt32(presyn_x) AS pre_x, toUInt32(presyn_y) AS pre_y, toUInt32(presyn_z) AS pre_z, toFloat32(centroid_x) AS x, toFloat32(centroid_y) AS y, toFloat32(centroid_z) AS z,
        toUInt32(postsyn_x) AS post_x, toUInt32(postsyn_y) AS post_y, toUInt32(postsyn_z) AS post_z FROM %s" "$1" "$(csv "$S3/$2" "$3" CSVWithNames)"; }
C='cleft_segid Float64, centroid_x Float64, centroid_y Float64, centroid_z Float64, presyn_x Float64, presyn_y Float64, presyn_z Float64, postsyn_x Float64, postsyn_y Float64, postsyn_z Float64, size Float64'
cx_load microns_volume_synapses $(( 3239275 + 29543557 + 107528678 )) "
    SELECT 'layer23' AS volume, id, pre_root_id AS pre_segment_id, post_root_id AS post_segment_id, cleft_vx AS size,
        pre_pos_x_vx AS pre_x, pre_pos_y_vx AS pre_y, pre_pos_z_vx AS pre_z, toFloat32(ctr_pos_x_vx) AS x, toFloat32(ctr_pos_y_vx) AS y, toFloat32(ctr_pos_z_vx) AS z,
        post_pos_x_vx AS post_x, post_pos_y_vx AS post_y, post_pos_z_vx AS post_z
    FROM file('$WORK_DIR/layer23.csv', CSVWithNames, 'id UInt64, pre_root_id UInt64, post_root_id UInt64, cleft_vx UInt32, ctr_pos_x_vx UInt32, ctr_pos_y_vx UInt32, ctr_pos_z_vx UInt32, pre_pos_x_vx UInt32, pre_pos_y_vx UInt32, pre_pos_z_vx UInt32, post_pos_x_vx UInt32, post_pos_y_vx UInt32, post_pos_z_vx UInt32')
    UNION ALL $(edges basil basil/synapse_graph/cleaned_final.csv.gz "$C, presyn_segid Float64, postsyn_segid Float64")
    UNION ALL $(edges interneuron interneuron/synapse_graph/final_edgelist_cleaned.csv.gz "$C, presyn_segid UInt64, postsyn_segid UInt64")"
log "all tables are loaded"
