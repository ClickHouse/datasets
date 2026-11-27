#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# The ESM Metagenomic Atlas is a frozen release (v2023_02); there is no update. Two files from
# Meta's public CDN, read in a stream:
#   esmatlas/v2023_02/metadata-rc2.parquet               16.9 GB, 773,846,840 rows
#   esmatlas/v0/highquality_clust30/highquality_clust30.fasta   8.0 GB
# Licence: "ESM Metagenomic Atlas ... data is available under a CC BY 4.0 license for academic and
# commercial use" (github.com/facebookresearch/esm).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$REPO_ROOT/lib/bio/tools.sh"
ensure_prereqs clickhouse curl
create_tables

META="https://dl.fbaipublicfiles.com/esmatlas/v2023_02/metadata-rc2.parquet"
HQ="https://dl.fbaipublicfiles.com/esmatlas/v0/highquality_clust30/highquality_clust30.fasta"

src_n="$(ch_query "SELECT count() FROM url('$META', Parquet)")"
log "esm_atlas_structures: $src_n rows in the Parquet"
s="$(create_staging esm_atlas_structures)"
ch_query "
    INSERT INTO \`$DB\`.\`$s\`
    SELECT
        assumeNotNull(id) AS id,
        toUInt32(ifNull(len, 0)) AS length,
        toFloat32(ifNull(plddt, 0)) AS plddt,
        toFloat32(ifNull(ptm, 0)) AS ptm,
        toUInt32(ifNull(num_conf, 0)) AS num_conf,
        ifNull(is_fragment, false) AS is_fragment,
        ifNull(sequenceChecksum, '') AS crc64,
        ifNull(esmfold_version, '') AS esmfold_version,
        ifNull(atlas_version, '') AS atlas_version,
        arrayFilter(x -> x != '', splitByChar(',', ifNull(sequence_dbs, ''))) AS sequence_dbs
    FROM url('$META', Parquet)
    SETTINGS max_insert_threads = 4, min_insert_block_size_rows = 100000000, min_insert_block_size_bytes = 2000000000"
n="$(table_rows "$s")"
[ "$n" = "$src_n" ] || die "esm_atlas_structures: staged $n of $src_n rows; not swapping"
replace_from_staging esm_atlas_structures "$s"
log "esm_atlas_structures: $n structures"

f2t="$(bio_tool fasta2tsv)"
s="$(create_staging esm_atlas_hq_clusters)"
curl -fsS -A "$BIO_UA" "$HQ" | "$f2t" 2> "$WORK_DIR/fasta2tsv.log" \
    | ch_insert_local "$s" "SELECT id, toUInt32(length(seq)) AS length, MD5(seq) AS sequence_md5, seq AS sequence FROM table" \
          --input-format TSV --structure 'id String, description String, seq String' \
    || die "the cluster FASTA load failed: $(cat "$WORK_DIR/fasta2tsv.log")"
rec="$(grep -oE '^fasta2tsv: [0-9]+ records' "$WORK_DIR/fasta2tsv.log" | awk '{print $2}')"
n="$(table_rows "$s")"
[ -n "$rec" ] && [ "$n" = "$rec" ] || die "esm_atlas_hq_clusters: staged $n rows, the FASTA has ${rec:-?}; not swapping"
replace_from_staging esm_atlas_hq_clusters "$s"
log "done: $n high-quality cluster representatives"
