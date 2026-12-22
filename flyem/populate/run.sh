#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# Loads Janelia FlyEM's three fruit fly connectomes - male CNS v1.0.1, MANC v1.2 and hemibrain v1.2 - from their public release buckets.
#
# The row counts are from the Feather footers (batches of 65,536) and line counts, read 2026-12-22.
# The files are immutable per version; a new version is a new path and new counts here.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$REPO_ROOT/lib/connectome.sh"
ensure_prereqs clickhouse curl aria2 python3
create_tables

MC=flyem-male-cns/v1.0.1/connectome-data/flat-connectome;  MCV=male-cns-v1.0.1-minconf-0.5
MC0=flyem-male-cns/v1.0/connectome-data/flat-connectome    # v1.0.1 did not republish the neurotransmitters
HB=hemibrain/v1.2/hemibrain-v1.2
MANC=manc-seg-v1p2/manc-v1.2-synapse-partners-minconf-0.0.feather
FILES=("$MC"/{body-annotations,body-stats,connectome-weights,syn-partners,syn-points}-"$MCV.feather" "$MC0"/{body-neurotransmitters,tbar-neurotransmitters}-male-cns-v1.0.feather "$MANC"
       "$HB"-{synapse-partners,synapse-points-with-body-roi-type-status,neuprint-mito-stats-filtered-20201207}.feather)
cx_fetch_gcs "${FILES[@]}"   # 35 GB
s() { printf "ifNull(toString(%s), '')" "$1"; }

cx_load flyem_malecns_neurons 211577 "
    SELECT toUInt64(a.bodyId) AS body, $(s a.type) AS type, $(s a.instance) AS instance, $(s a.superclass) AS superclass, $(s a.class) AS class,
        $(s a.subclass) AS subclass, $(s a.supertype) AS supertype, $(s a.status) AS status, $(s a.statusLabel) AS status_label,
        $(s a.somaSide) AS soma_side, $(s a.rootSide) AS root_side, $(s a.somaNeuromere) AS soma_neuromere,
        $(s a.entryNerve) AS entry_nerve, $(s a.exitNerve) AS exit_nerve, $(s a.birthtime) AS birthtime,
        $(s a.itoleeHl) AS itolee_hemilineage, $(s a.trumanHl) AS truman_hemilineage, $(s a.dimorphism) AS dimorphism, $(s a.fruDsx) AS fru_dsx,
        $(s a.receptorType) AS receptor_type, $(s a.serialMotif) AS serial_motif,
        $(s a.flywireType) AS flywire_type, $(s a.hemibrainType) AS hemibrain_type, $(s a.mancType) AS manc_type,
        toUInt64OrNull(toString(a.mancBodyid)) AS manc_body, toUInt64OrNull(toString(a.mancGroup)) AS manc_group,
        toUInt64OrNull(toString(a.mancSerial)) AS manc_serial, toUInt64OrNull(toString(a.group)) AS group, toUInt64OrNull(toString(a.mcnsSerial)) AS mcns_serial,
        toInt16OrNull(toString(a.assignedOlHex1)) AS optic_lobe_hex1, toInt16OrNull(toString(a.assignedOlHex2)) AS optic_lobe_hex2,
        $(s a.synonyms) AS synonyms, $(s a.matchingNotes) AS matching_notes, $(s a.vfbId) AS vfb_id,
        arrayMap(v -> assumeNotNull(v), a.somaLocation) AS soma_location, arrayMap(v -> assumeNotNull(v), a.tosomaLocation) AS tosoma_location,
        $(s n.predicted_nt) AS predicted_nt, toFloat32(n.predicted_nt_confidence) AS predicted_nt_confidence,
        $(s n.celltype_predicted_nt) AS celltype_predicted_nt, $(s n.consensus_nt) AS consensus_nt, $(s n.ground_truth) AS ground_truth_nt
    FROM $(cx_arrow "$MC/body-annotations-$MCV.feather") AS a
    LEFT JOIN $(cx_arrow "$MC0/body-neurotransmitters-male-cns-v1.0.feather") AS n ON n.body = a.bodyId" --join_use_nulls 1

cx_load flyem_malecns_bodies 88404403 "
    SELECT toUInt64(body) AS body, toUInt32(rank) AS rank, toUInt32(pre) AS pre, toUInt32(post) AS post, toUInt32(downstream) AS downstream, toUInt32(synweight) AS synweight,
        toUInt32(axonIn) AS axon_in, toUInt32(dendriteIn) AS dendrite_in, toUInt32(axonOut) AS axon_out, toUInt32(dendriteOut) AS dendrite_out,
        $(s status_fine) AS status, $(s superclass) AS superclass, $(s class) AS class, $(s type) AS type, $(s instance) AS instance
    FROM $(cx_arrow "$MC/body-stats-$MCV.feather")"

cx_load flyem_malecns_connections 151856684 "
    SELECT toUInt64(body_pre) AS body_pre, toUInt64(body_post) AS body_post, toUInt32(weight) AS weight, toUInt32(weightAxonDendrite) AS axon_dendrite,
        toUInt32(weightAxonAxon) AS axon_axon, toUInt32(weightDendriteDendrite) AS dendrite_dendrite, toUInt32(weightDendriteAxon) AS dendrite_axon
    FROM $(cx_arrow "$MC/connectome-weights-$MCV.feather")"

# pairs <file> <region column> <more columns>: the partner tables of the male CNS and MANC
pairs() { printf "SELECT toUInt64(body_pre) AS body_pre, toUInt64(body_post) AS body_post, %s AS region,
        toUInt32(x_pre) AS x_pre, toUInt32(y_pre) AS y_pre, toUInt32(z_pre) AS z_pre, assumeNotNull(conf_pre) AS conf_pre,
        toUInt32(x_post) AS x_post, toUInt32(y_post) AS y_post, toUInt32(z_post) AS z_post, assumeNotNull(conf_post) AS conf_post%s FROM %s" "$(s "$2")" "$3" "$(cx_arrow "$1")"; }
cx_load flyem_malecns_synapses 311833243 "$(pairs "$MC/syn-partners-$MCV.feather" primary_post \
    ", $(s compartment_pre) AS compartment_pre, $(s compartment_post) AS compartment_post")"
cx_load flyem_manc_synapses 86952391 "$(pairs "$MANC" roi_post '')"

# A site is in at most one optic lobe, so the left and right columns fold into one.
lr() { printf "if(ifNull(%s, '<unspecified>') != '<unspecified>', toString(%s), ifNull(toString(%s), ''))" "$1" "$1" "$2"; }
cx_load flyem_malecns_synapse_points 357489383 "
    SELECT assumeNotNull(point_id) AS point_id, toUInt64(body) AS body, toUInt64(sv) AS supervoxel, $(s kind) AS kind,
        toUInt32(x) AS x, toUInt32(y) AS y, toUInt32(z) AS z, assumeNotNull(conf) AS conf, $(s compartment) AS compartment,
        $(s major) AS major, $(s superprimary) AS superprimary, $(s primary) AS region, $(s subprimary) AS subprimary,
        $(lr medulla_l_column medulla_r_column) AS medulla_column, $(lr lobula_l_column lobula_r_column) AS lobula_column,
        $(lr lobula_plate_l_column lobula_plate_r_column) AS lobula_plate_column, $(lr medulla_l_layer medulla_r_layer) AS medulla_layer,
        $(lr lobula_l_layer lobula_r_layer) AS lobula_layer, $(lr lobula_plate_l_layer lobula_plate_r_layer) AS lobula_plate_layer
    FROM $(cx_arrow "$MC/syn-points-$MCV.feather")"

cx_load flyem_malecns_tbars 45656140 "
    SELECT assumeNotNull(point_id) AS point_id, toUInt64(body) AS body, toUInt64(sv) AS supervoxel, toUInt32(x) AS x, toUInt32(y) AS y, toUInt32(z) AS z,
        assumeNotNull(conf) AS conf, $(s major) AS major, $(s primary) AS region,
        ifNull(nt_acetylcholine_prob, 0) AS acetylcholine, ifNull(nt_dopamine_prob, 0) AS dopamine, ifNull(nt_gaba_prob, 0) AS gaba, ifNull(nt_glutamate_prob, 0) AS glutamate,
        ifNull(nt_histamine_prob, 0) AS histamine, ifNull(nt_octopamine_prob, 0) AS octopamine, ifNull(nt_serotonin_prob, 0) AS serotonin, $(s split) AS split
    FROM $(cx_arrow "$MC0/tbar-neurotransmitters-male-cns-v1.0.feather")"

# MANC's annotations are published for its neuroglancer scene: parallel arrays, tags as indexes.
fetch https://storage.googleapis.com/manc-seg-v1p2/manc-seg-v1.2/segment_properties_v1.2.3/info "$WORK_DIR/manc.json" || die "no MANC annotations"
python3 -I - "$WORK_DIR/manc.json" > "$WORK_DIR/manc.jsonl" <<'PY' || die "the MANC annotations have a new layout"
import json, sys
i = json.load(open(sys.argv[1]))['inline']
p = {x['id']: x for x in i['properties']}
assert set(p) == {'type', 'PreSyn', 'PostSyn', 'tags'}, sorted(p)
names = p['tags']['tags']
for n, b in enumerate(i['ids']):
    print(json.dumps({'body': int(b), 'type': p['type']['values'][n], 'pre': p['PreSyn']['values'][n], 'post': p['PostSyn']['values'][n],
                      'tags': [names[t] for t in p['tags']['values'][n]]}))
PY
cx_load flyem_manc_neurons 102158 "SELECT * FROM file('$WORK_DIR/manc.jsonl', JSONEachRow, 'body UInt64, type String, pre UInt32, post UInt32, tags Array(String)')"

fetch "https://storage.googleapis.com/$HB-all-traced-adjacencies.tar.gz" "$WORK_DIR/adjacencies.tar.gz" || die "no hemibrain adjacencies"
tar xzOf "$WORK_DIR/adjacencies.tar.gz" hemibrain-v1.2-all-traced-adjacencies/neurons.csv > "$WORK_DIR/hemibrain-neurons.csv"
cx_load flyem_hemibrain_neurons "$(clickhouse local --path "$WORK_DIR/count" --query "SELECT count() FROM file('$WORK_DIR/hemibrain-neurons.csv', CSVWithNames, 'bodyId UInt64, type String, instance String')")" \
    "SELECT bodyId AS body, type, instance FROM file('$WORK_DIR/hemibrain-neurons.csv', CSVWithNames, 'bodyId UInt64, type String, instance String')"

# The pairs are packed positions, z << 42 | y << 21 | x, and the bodies are in the table of sites. An
# inner join, so a pair whose site is missing would show as a wrong row count.
pts() { printf "SELECT bitOr(bitOr(bitShiftLeft(toUInt64(z), 42), bitShiftLeft(toUInt64(y), 21)), toUInt64(x)) AS id, toUInt64(body) AS body, assumeNotNull(conf) AS conf,
        $(s roi) AS roi, $(s type) AS type FROM $(cx_arrow "$HB-synapse-points-with-body-roi-type-status.feather") WHERE kind = '%s'" "$1"; }
cx_load flyem_hemibrain_synapses 64139744 "
    SELECT a.body AS body_pre, b.body AS body_post, b.roi AS region,
        toUInt32(bitAnd(p.pre_id, 2097151)) AS x_pre, toUInt32(bitAnd(bitShiftRight(p.pre_id, 21), 2097151)) AS y_pre, toUInt32(bitShiftRight(p.pre_id, 42)) AS z_pre, a.conf AS conf_pre,
        toUInt32(bitAnd(p.post_id, 2097151)) AS x_post, toUInt32(bitAnd(bitShiftRight(p.post_id, 21), 2097151)) AS y_post, toUInt32(bitShiftRight(p.post_id, 42)) AS z_post, b.conf AS conf_post,
        a.type AS type_pre, b.type AS type_post
    FROM (SELECT assumeNotNull(pre_id) AS pre_id, assumeNotNull(post_id) AS post_id FROM $(cx_arrow "$HB-synapse-partners.feather")) AS p
    INNER JOIN ($(pts PreSyn)) AS a ON a.id = p.pre_id
    INNER JOIN ($(pts PostSyn)) AS b ON b.id = p.post_id" --max_memory_usage 24000000000 --join_algorithm grace_hash --grace_hash_join_initial_buckets 4

fetch "https://storage.googleapis.com/$HB-tbar-neurotransmitters.feather.bz2" "$WORK_DIR/tbars.bz2" || die "no hemibrain neurotransmitters"
bzip2 -dc "$WORK_DIR/tbars.bz2" > "$WORK_DIR/tbars.feather"
cx_load flyem_hemibrain_tbars 9496607 "
    SELECT toUInt64(body) AS body, toUInt64(sv) AS supervoxel, $(s roi) AS region, toUInt32(x) AS x, toUInt32(y) AS y, toUInt32(z) AS z, assumeNotNull(conf) AS conf,
        toFloat32(assumeNotNull(\`nts_8.gaba\`)) AS gaba, toFloat32(assumeNotNull(\`nts_8.acetylcholine\`)) AS acetylcholine, toFloat32(assumeNotNull(\`nts_8.glutamate\`)) AS glutamate,
        toFloat32(assumeNotNull(\`nts_8.serotonin\`)) AS serotonin, toFloat32(assumeNotNull(\`nts_8.octopamine\`)) AS octopamine, toFloat32(assumeNotNull(\`nts_8.dopamine\`)) AS dopamine,
        toFloat32(assumeNotNull(\`nts_8.neither\`)) AS neither
    FROM file('$WORK_DIR/tbars.feather', Arrow)"
rm -f "$WORK_DIR/tbars.feather"

cx_load flyem_hemibrain_mitochondria 6028264 "
    SELECT toUInt64(mito_id) AS mito_id, toUInt64(body) AS body, $(s cell_type) AS type, $(s roi) AS region, toUInt32(x) AS x, toUInt32(y) AS y, toUInt32(z) AS z,
        toUInt64(total_size) AS size, toUInt8(majority_class) AS majority_class, toUInt64(class_1) AS class_1, toUInt64(class_2) AS class_2, toUInt64(class_3) AS class_3,
        toFloat32(r0) AS r0, toFloat32(r1) AS r1, toFloat32(r2) AS r2, toFloat32(eccentricity) AS eccentricity
    FROM $(cx_arrow "$HB-neuprint-mito-stats-filtered-20201207.feather")"
cx_load flyem_hemibrain_contacts 10719510 "
    SELECT * FROM $(cx_gcs hemibrain/v1.2/traced-uncropped-contact-sizes.csv.gz CSVWithNames 'body_a UInt64, body_b UInt64, x UInt32, y UInt32, z UInt32, contact_voxels UInt32')"
for f in "${FILES[@]}"; do rm -f "$WORK_DIR/$(basename "$f")"; done
log "all tables are loaded"
