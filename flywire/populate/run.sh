#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# Loads FlyWire, the connectome of a female fruit fly brain (materialization 783), from its Zenodo records: synapses, connections, annotated neurons, skeletons.
#
# Zenodo serves ranges slowly, so its files are downloaded whole. Counts from the Feather and Parquet footers.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$REPO_ROOT/lib/connectome.sh"
ensure_prereqs clickhouse curl aria2 unzip
create_tables
Z=https://zenodo.org/api/records

get() { cx_fetch "$Z/$1/files/$2/content" "$3" 4; }   # four connections: a single one gets about 1 MB/s
get 10676866 proofread_root_ids_783.npy proofread.npy
get 23037340 flyconnectome/flywire_annotations-v3.2.0.zip annotations.zip
for n in 1_neuron 2_non_neuron; do unzip -p "$WORK_DIR/annotations.zip" "*/Supplemental_file${n}_annotations.tsv" > "$WORK_DIR/$n.tsv"; done

COMMON='supervoxel_id root_id pos_x pos_y pos_z soma_x soma_y soma_z nucleus_id flow super_class cell_class cell_sub_class cell_type hemibrain_type ito_lee_hemilineage hartenstein_hemilineage top_nt top_nt_conf known_nt known_nt_source side nerve vfb_id fbbt_id status'
MORE='supertype dimorphism matching_notes fru_dsx synonyms'
for c in $COMMON; do for n in 1_neuron 2_non_neuron; do head -1 "$WORK_DIR/$n.tsv" | tr '\t' '\n' | grep -qx "$c" || die "$n: no column $c"; done; done
for c in $MORE; do head -1 "$WORK_DIR/1_neuron.tsv" | tr '\t' '\n' | grep -qx "$c" || die "no column $c"; done
str() { sed -E 's/ +/ String, /g; s/$/ String/' <<<"$1"; }
ann() { # ann <file> <is_neuron> <structure> <the columns only file 1 has>
    printf "SELECT toUInt64(a.root_id) AS root_id, toUInt64OrZero(a.supervoxel_id) AS supervoxel_id, %s AS is_neuron, root_id IN (SELECT toUInt64(array) FROM file('$WORK_DIR/proofread.npy', Npy, 'array Int64')) AS proofread,
        flow, super_class, cell_class, cell_sub_class, %s, cell_type, hemibrain_type, ito_lee_hemilineage, hartenstein_hemilineage, top_nt, toFloat32OrNull(a.top_nt_conf) AS top_nt_conf,
        known_nt, known_nt_source, side, nerve, vfb_id, fbbt_id, status, toFloat64OrZero(pos_x) AS x, toFloat64OrZero(pos_y) AS y, toFloat64OrZero(pos_z) AS z,
        toFloat64OrNull(a.soma_x) AS soma_x, toFloat64OrNull(a.soma_y) AS soma_y, toFloat64OrNull(a.soma_z) AS soma_z, toUInt64OrNull(replaceRegexpOne(a.nucleus_id, '[.]0\$', '')) AS nucleus_id
        FROM file('$WORK_DIR/%s.tsv', TSVWithNames, '%s') AS a" "$2" "$4" "$1" "$3"; }
cx_load flywire_neurons $(( $(wc -l < "$WORK_DIR/1_neuron.tsv") + $(wc -l < "$WORK_DIR/2_non_neuron.tsv") - 2 )) "
    $(ann 1_neuron true "$(str "$COMMON $MORE")" 'supertype, dimorphism, matching_notes, fru_dsx, synonyms')
    UNION ALL $(ann 2_non_neuron false "$(str "$COMMON")" "'' AS supertype, '' AS dimorphism, '' AS matching_notes, '' AS fru_dsx, '' AS synonyms")"

f32() { printf "toFloat32(ifNull(%s, 0)) AS %s" "$1" "$2"; }
get 10676866 proofread_connections_783.feather connections.feather
cx_load flywire_connections 16847997 "
    SELECT toUInt64(pre_pt_root_id) AS pre_root_id, toUInt64(post_pt_root_id) AS post_root_id, ifNull(neuropil, '') AS neuropil, toUInt32(syn_count) AS synapses,
        $(for t in gaba ach glut oct ser da; do f32 "${t}_avg" "$t"; echo; done | paste -sd,)
    FROM file('$WORK_DIR/connections.feather', Arrow)"

get 10676866 flywire_synapses_783.feather synapses.feather
cx_load flywire_synapses 130054535 "
    SELECT toUInt64(id) AS id, toUInt64(pre_pt_root_id) AS pre_root_id, toUInt64(post_pt_root_id) AS post_root_id, ifNull(s.neuropil, '') AS neuropil,
        $(f32 s.connection_score connection_score), toUInt8(s.cleft_score) AS cleft_score, $(for t in gaba ach glut oct ser da; do f32 "s.$t" "$t"; echo ,; done)
        toUInt32(pre_pt_position_x) AS pre_x, toUInt32(pre_pt_position_y) AS pre_y, toUInt32(pre_pt_position_z) AS pre_z,
        toUInt32(post_pt_position_x) AS post_x, toUInt32(post_pt_position_y) AS post_y, toUInt32(post_pt_position_z) AS post_z
    FROM file('$WORK_DIR/synapses.feather', Arrow) AS s"

get 10877326 sk_lod1_783_healed_ds2.parquet skeletons.parquet
cx_load flywire_skeleton_nodes "$(clickhouse local --path "$WORK_DIR/count" --query "SELECT num_rows FROM file('$WORK_DIR/skeletons.parquet', ParquetMetadata)")" "
    SELECT toUInt64(neuron) AS root_id, toUInt32(node_id) AS node, toInt32(parent_id) AS parent, assumeNotNull(s.x) AS x, assumeNotNull(s.y) AS y, assumeNotNull(s.z) AS z, assumeNotNull(s.radius) AS radius
    FROM file('$WORK_DIR/skeletons.parquet', Parquet) AS s"
log "all tables are loaded"
