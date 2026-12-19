#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 30d
# Loads Re-LAION-5B research-safe from Hugging Face: the en, multi and nolang repositories in full, each at a pinned revision, one deduplicated insert per Parquet file with a ledger.
#
# The repositories are gated: HF_TOKEN in config.env must belong to an account that has accepted
# LAION's conditions on all three (AlexeyMilovidov did on 2026-12-18). Without it the plan fails
# with a 403 before anything is written.
#
# 384 files of ~3.4 GB (128 per repository): 2,097,693,557 rows in en, 2,057,910,491 in multi and
# 1,191,322,726 in nolang, 5,346,926,774 in all (summed from the Parquet footers, 2026-12-18).
# The caption text index roughly halves the insert rate, as it does for fineweb.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$REPO_ROOT/lib/hf-import.sh"
ensure_prereqs clickhouse curl python3
[ -n "${HF_TOKEN:-}" ] || die "HF_TOKEN is not set; the Re-LAION repositories are gated"
create_tables

HF_DST=relaion_5b
HF_LEDGER=relaion_5b_files
HF_FILES='^part-[0-9]{5}-[0-9a-f-]+-c000\.snappy\.parquet$'
# ~300-500 bytes a row before compression (exif is the long one): 1 Mi rows is a part well under
# the 1 GiB packed-part threshold.
HF_BLOCK_ROWS="${RELAION_BLOCK_ROWS:-1048576}"
# Declared, never inferred. The source's columns are all Nullable; these are NULL in practice
# (measured on files of all three): similarity (rarely), LANGUAGE (rarely), and width, height,
# original_*, exif, md5, error_message - all together, exactly when the download did not succeed.
STRUCTURE_COMMON='url String, similarity Nullable(Float64), hash Int64, pwatermark Float32, punsafe Float32,
    caption String, key String, status String, error_message Nullable(String),
    width Nullable(Int64), height Nullable(Int64), original_width Nullable(Int64), original_height Nullable(Int64),
    exif Nullable(String), md5 Nullable(String)'

# select_for <subset> <language expression>
select_for() {
    # key is always ten digits; toUInt32 throws on anything else rather than writing a zero.
    # similarity converts to Float32 without loss (checked: every value round-trips).
    printf '%s' "$(hf_domain_sql url) AS domain, url, caption, '$1' AS subset, $2 AS language,
        toFloat32(similarity) AS similarity, punsafe, pwatermark, hash,
        toUInt32(key) AS key, status, error_message,
        accurateCast(width, 'Nullable(UInt32)') AS width, accurateCast(height, 'Nullable(UInt32)') AS height,
        accurateCast(original_width, 'Nullable(UInt32)') AS original_width,
        accurateCast(original_height, 'Nullable(UInt32)') AS original_height, exif, md5"
}

# load_subset <subset> <repository> <revision> <language expression> [extra structure]
load_subset() {
    HF_REPO="$2" HF_REVISION="$3" HF_PLAN="$STATE_DIR/files-$1.txt"
    HF_STRUCTURE="$STRUCTURE_COMMON${5:+, $5}"
    HF_SELECT="$(select_for "$1" "$4")"
    hf_plan
    hf_run "${RELAION_PARALLEL:-4}"
}

# The table settings hf_prepare applies are the same for every subset; its checks want the
# per-repository variables set, which they are not yet.
HF_REPO=- HF_REVISION=- HF_STRUCTURE=- HF_SELECT=- hf_prepare

failed=0
load_subset en     laion/relaion2B-en-research-safe     "${RELAION_EN_REVISION:-dbf872084b4aef8d6d7f4e0f8e255523436cf390}"     "'en'" || failed=1
load_subset multi  laion/relaion2B-multi-research-safe  "${RELAION_MULTI_REVISION:-6f07ad444c4e6e073dbb441806628b8fedc73d7c}"  "ifNull(LANGUAGE, '')" 'LANGUAGE Nullable(String)' || failed=1
load_subset nolang laion/relaion1b-nolang-research-safe "${RELAION_NOLANG_REVISION:-e92d45a28633603b6e75d8a6aeaa10ec7a13fdf9}" "''" || failed=1
[ "$failed" = 0 ] || die "not every file is loaded; re-run to continue"

# The ledger names each planned file once, and its sum is the table's count.
planned="$(cat "$STATE_DIR"/files-{en,multi,nolang}.txt | wc -l)"
files="$(ch_query "SELECT uniqExact(path) FROM \`$DB\`.relaion_5b_files")"
dup="$(ch_query "SELECT count() - uniqExact(path) FROM \`$DB\`.relaion_5b_files")"
ledger="$(ch_query "SELECT sum(rows) FROM \`$DB\`.relaion_5b_files")"
rows="$(table_rows relaion_5b)"
[ "$files" = "$planned" ] || die "the ledger has $files files, the plans $planned"
[ "$dup" = 0 ] || die "$dup files are in the ledger twice"
[ "$rows" = "$ledger" ] || die "relaion_5b holds $rows rows, the ledger says $ledger"
# The sum of the 384 files' Parquet footers at the pinned revisions, read 2026-12-18.
want="${RELAION_EXPECTED_ROWS:-5346926774}"
[ "$rows" = "$want" ] || die "relaion_5b holds $rows rows, the three repositories have $want"
# Content, once: research-safe removed everything LAION's detector scored above 0.45, and the size
# columns are NULL exactly when LAION's download failed. Both scan the table (~20 minutes).
[ "$(ch_query "SELECT countIf(punsafe > 0.45) FROM \`$DB\`.relaion_5b")" = 0 ] || die "relaion_5b has rows above the research-safe NSFW threshold"
[ "$(ch_query "SELECT countIf((status = 'success') != isNotNull(width)) FROM \`$DB\`.relaion_5b")" = 0 ] || die "relaion_5b: size columns disagree with the download status"
log "relaion_5b: $(printf "%'d" "$rows") rows from $files files, matching the ledger and the repositories"
