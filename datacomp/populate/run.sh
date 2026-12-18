#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 30d
# Loads DataComp CommonPool xlarge from Hugging Face (mlfoundations/datacomp_xlarge), every Parquet file at a pinned revision, one deduplicated insert per file with a ledger.
#
# WHY NOT THE CLOUD COPY. The ClickHouse Cloud service in AI_CH_* (config.env) holds a
# default.datacomp with these columns, and copying it was the first plan. It has 11,806,370,346
# rows; the dataset has 12,799,001,169 (Hugging Face's own count, checked 2026-12-02) - 92%, with
# no record of which files are missing. The source is Hugging Face, it is immutable at a commit,
# and it reads at ~185 MB/s per connection, so the load goes to it directly.
#
# Only the Parquet files: each has a sibling .npz with the CLIP embeddings, not loaded.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$REPO_ROOT/lib/hf-import.sh"
ensure_prereqs clickhouse curl python3
create_tables

HF_REPO=mlfoundations/datacomp_xlarge
HF_REVISION="${DATACOMP_REVISION:-2ee99257ee8af28386835355897ce5da07cca010}"
HF_FILES='^part_[0-9]+/[0-9a-f]+\.parquet$'
HF_DST=datacomp
HF_LEDGER=datacomp_files
HF_STRUCTURE='uid String, url String, text String, original_width Int64, original_height Int64, clip_b32_similarity_score Float32, clip_l14_similarity_score Float32, face_bboxes Array(Array(Float64)), sha256 String'
# accurateCast fails the insert on a negative or oversized dimension instead of wrapping it.
HF_SELECT="$(hf_domain_sql url) AS domain, url, text, uid,
    accurateCast(original_width, 'UInt32') AS original_width, accurateCast(original_height, 'UInt32') AS original_height,
    clip_b32_similarity_score, clip_l14_similarity_score, face_bboxes, sha256"
# ~200 bytes a row before compression: 1 M rows is a part of ~200 MiB.
HF_BLOCK_ROWS="${DATACOMP_BLOCK_ROWS:-1048576}"

hf_prepare
hf_plan
hf_run "${DATACOMP_PARALLEL:-4}" || die "not every file is loaded; re-run to continue"
hf_verify "${DATACOMP_EXPECTED_ROWS:-12799001169}"
