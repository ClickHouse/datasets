#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 7d
# Loads H01, the human cortex connectome: synapses, cell bodies, per-segment counts (c3), and all the objects of the c2 agglomeration with their contacts, 201 files with a ledger.
#
# Counts: synapses from the Avro block headers, segments from the lines of the 452 CSV files, 2026-12-22.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$REPO_ROOT/lib/connectome.sh"
ensure_prereqs clickhouse curl
create_tables
R=h01-release/data

# somas.csv writes NULL for what is not known; the header is checked because the read is by name.
fetch "https://storage.googleapis.com/$R/20210601/c3/tables/somas.csv" "$WORK_DIR/somas.csv" || die "no somas.csv"
[ "$(head -1 "$WORK_DIR/somas.csv" | tr -d '"\r')" = soma_id,base_seg_id,c2_rep_strict,c2_rep_manual,c3_rep_strict,c3_rep_manual,proofread_104_rep,x,y,z,celltype,layer ] \
    || die "somas.csv has a new header"
cx_load h01_somas "$(( $(wc -l < "$WORK_DIR/somas.csv") - 1 ))" "
    SELECT toUInt32(soma_id) AS soma_id, if(celltype = 'NULL', '', celltype) AS cell_type, if(layer = 'NULL', '', layer) AS layer,
        toUInt64OrZero(c3_rep_strict) AS c3_segment_id, toUInt64OrZero(c3_rep_manual) AS c3_segment_id_manual,
        toUInt64OrZero(c2_rep_strict) AS c2_segment_id, toUInt64OrZero(c2_rep_manual) AS c2_segment_id_manual,
        toUInt64OrZero(base_seg_id) AS base_segment_id, toUInt64OrZero(proofread_104_rep) AS proofread_segment_id, toUInt32(s.x) AS x, toUInt32(s.y) AS y, toUInt32(s.z) AS z
    FROM file('$WORK_DIR/somas.csv', CSVWithNames, 'soma_id String, base_seg_id String, c2_rep_strict String, c2_rep_manual String, c3_rep_strict String, c3_rep_manual String, proofread_104_rep String, x String, y String, z String, celltype String, layer String') AS s"

n='num_axon,num_dendrite,num_astrocyte,num_soma,num_cilium,num_ais,num_myelinated_axon,num_myelin_internal,num_spine,num_incoming_excitatory,num_incoming_inhibitory,num_outgoing_excitatory,num_outgoing_inhibitory'
cx_load h01_segments 777154918 "
    SELECT c3_id AS segment_id, $(tr ',' '\n' <<<"$n" | sed -E 's/^num_(.*)$/num_\1 AS \1/' | paste -sd,)
    FROM $(cx_gcs "$R/20210601/c3/tables/segments/counts*.csv.gz" CSVWithNames "c3_id UInt64, $(sed 's/,/ UInt32, /g' <<<"$n") UInt32")" --max_threads 8

i() { printf "toUInt%s(ifNull(%s, 0))" "$2" "$1"; }
side() { # side <avro record> <prefix>
    local p="tupleElement(assumeNotNull($1)" c="assumeNotNull(tupleElement(assumeNotNull($1), 'centroid'))"
    printf "%s AS %s_segment_id, %s AS %s_site_id, toUInt64OrZero(ifNull(%s, 'base_neuron_id'), '')) AS %s_base_segment_id, ifNull(%s, 'class_label'), '') AS %s_class, " \
        "$(i "$p, 'neuron_id')" 64)" "$2" "$(i "$p, 'id')" 64)" "$2" "$p" "$2" "$p" "$2"
    printf "%s AS %s_x, %s AS %s_y, %s AS %s_z" "$(i "$c.x" 32)" "$2" "$(i "$c.y" 32)" "$2" "$(i "$c.z" 32)" "$2"; }
cx_load h01_synapses 166216068 "
    SELECT $(side pre_synaptic_site pre), $(side post_synaptic_partner post), $(i type 8) AS type, toFloat32(ifNull(confidence, 0)) AS confidence,
        $(i "assumeNotNull(location).x" 32) AS x, $(i "assumeNotNull(location).y" 32) AS y, $(i "assumeNotNull(location).z" 32) AS z,
        $(i "assumeNotNull(tupleElement(assumeNotNull(bounding_box), 'size')).x" 16) AS size_x, $(i "assumeNotNull(tupleElement(assumeNotNull(bounding_box), 'size')).y" 16) AS size_y,
        $(i "assumeNotNull(tupleElement(assumeNotNull(bounding_box), 'size')).z" 16) AS size_z
    FROM $(cx_gcs "$R/20210729/c3/synapses/exported/export000000000{000..165}" Avro)" --max_threads 8

# The objects: 201 gzipped JSON files of 1.2 GB, about 18 million lines each. A unit is one file; its insert
# carries a deduplication token and its blocks are cut by row count on one thread, so a repeated
# insert adds only what is missing, and the ledger row follows it (as in lib/hf-import.sh).
OB="$R/20250318/agg20201123c2_objinfo"
cx_pack h01_objects
ch_query "ALTER TABLE \`$DB\`.h01_objects MODIFY SETTING non_replicated_deduplication_window = 100000"
object_file() {
    local f="$1" n url="https://storage.googleapis.com/$OB/$1"
    n="$(curl -sSf --retry 5 "$url" | gzip -dc | wc -l)" && [ "$n" -gt 0 ] || { warn "$f: could not count"; return 1; }
    CH_INSERT_ARGS=(--max_insert_threads 1 --max_threads 1 --max_parsing_threads 1 --input_format_parallel_parsing 0 --max_insert_block_size 1048576
                    --min_insert_block_size_rows 1048576 --min_insert_block_size_bytes 0 --insert_deduplicate 1 --insert_deduplication_token "h01_objects:$f")
    curl -sSf --retry 5 "$url" | gzip -dc | ch_insert_local h01_objects "
        SELECT id, num_voxels AS voxels, bbox.start.x AS x, bbox.start.y AS y, bbox.start.z AS z, bbox.size.x AS size_x, bbox.size.y AS size_y, bbox.size.z AS size_z,
            interface_ids.key AS neighbors, interface_ids.value AS contacts
        FROM table" --input-format JSONEachRow --max_threads 1 --input_format_parallel_parsing 0 --max_block_size 65536 --input_format_skip_unknown_fields 1 \
        --structure 'id UInt64, num_voxels UInt64, bbox Tuple(start Tuple(x UInt32, y UInt32, z UInt32), size Tuple(x UInt32, y UInt32, z UInt32)), interface_ids Array(Tuple(key UInt64, value UInt32))' \
        || { warn "$f: the insert failed; the next run adds what is missing"; return 1; }
    ch_query "INSERT INTO \`$DB\`.h01_files (path, rows, loaded_at) VALUES ('$f', $n, now())"
}
if [ -z "${CX_ONLY:-}" ] || grep -qw h01_objects <<<"$CX_ONLY"; then
    ch_query "SELECT path FROM \`$DB\`.h01_files FORMAT TSV" | sort > "$WORK_DIR/loaded.txt"
    for f in $(seq -f 'export-%012.0f' 0 "${H01_LAST_FILE:-200}" | comm -23 - "$WORK_DIR/loaded.txt"); do
        while [ "$(jobs -rp | wc -l)" -ge "${H01_PARALLEL:-3}" ]; do wait -n || true; done
        ( object_file "$f" || { sleep 60; object_file "$f"; } || warn "$f: gave up" ) </dev/null &
    done
    wait
    [ "$(ch_query "SELECT uniqExact(path) FROM \`$DB\`.h01_files")" = "$(( ${H01_LAST_FILE:-200} + 1 ))" ] || die "not every object file is loaded; run it again"
    [ "$(table_rows h01_objects)" = "$(ch_query "SELECT sum(rows) FROM \`$DB\`.h01_files")" ] || die "h01_objects disagrees with its ledger"
fi
log "all tables are loaded"
