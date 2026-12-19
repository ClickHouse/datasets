#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 14d
# Loads LAION-Natural embeddings from Hugging Face (andropar/relaion2b-natural-embeddings), all 2,298 Parquet files at a pinned revision, one deduplicated insert per file with a ledger.
#
# 514 million rows of url, natural score, the row in LAION-2B-en's original embeddings, and a
# 768-dimension embedding; ~3.1 KB a row, 711 GB of Parquet. Public, CC BY 4.0, no token needed.
#
# Each file has a handful of exact repeats (9 pairs of the same url and feature_row_id in a file of
# 223,906), which the source has and so does the table.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$REPO_ROOT/lib/hf-import.sh"
ensure_prereqs clickhouse curl python3
create_tables

HF_REPO=andropar/relaion2b-natural-embeddings
HF_REVISION="${LAION_NATURAL_REVISION:-bfc7465dcf1245bd605d35dcaf5d2177bbc2025a}"
HF_FILES='^data/relaion2b_features_[0-9]{5}\.parquet$'
HF_DST=laion_natural
HF_LEDGER=laion_natural_files
# Declared, never inferred: the source types every column Nullable, and none is NULL (checked).
HF_STRUCTURE='url String, natural_score Float32, feature_row_id Int64, embedding Array(Float32)'
HF_SELECT="$(hf_domain_sql url) AS domain, url, natural_score, accurateCast(feature_row_id, 'UInt64') AS feature_row_id, embedding"
# ~3.1 KB a row: 256 Ki rows is a part of ~800 MB, under the 1 GiB packed-part threshold.
HF_BLOCK_ROWS="${LAION_NATURAL_BLOCK_ROWS:-262144}"

hf_prepare
hf_plan
hf_run "${LAION_NATURAL_PARALLEL:-3}" || die "not every file is loaded; re-run to continue"
# The sum of the 2,298 files' Parquet footers at the pinned revision, read 2026-12-19.
hf_verify "${LAION_NATURAL_EXPECTED_ROWS:-514367913}"

# Nothing outside the cleaned release: every URL is one of relaion_5b's en subset (the card says so;
# one file of 223,906 was checked before the load). Off the writer: both sides' URL hashes are
# streamed out once - 2.1 B and 514 M of them, ~17 and ~4 GB - and compared here. The smaller side is
# the set, an eighth of the hash space at a time (~64 M hashes), and the en hashes stream past it:
# every URL is there exactly when the distinct matches number the distinct URLs.
table_exists relaion_5b || die "relaion_5b is not loaded; the URLs cannot be checked against it"
ch_query "SELECT cityHash64(url) AS h FROM \`$DB\`.relaion_5b WHERE subset = 'en' FORMAT Native" --max_threads 4 > "$WORK_DIR/relaion_en.native" \
    || die "could not read relaion_5b"
ch_query "SELECT cityHash64(url) AS h FROM \`$DB\`.laion_natural FORMAT Native" --max_threads 4 > "$WORK_DIR/natural.native" \
    || die "could not read laion_natural"
outside=0
for p in 0 1 2 3 4 5 6 7; do
    read -r urls found < <(ch_local --query "
        SELECT (SELECT uniqExact(h) FROM file('$WORK_DIR/natural.native', Native) WHERE h % 8 = $p),
               uniqExact(h)
        FROM file('$WORK_DIR/relaion_en.native', Native)
        WHERE h % 8 = $p AND h IN (SELECT h FROM file('$WORK_DIR/natural.native', Native) WHERE h % 8 = $p)
        FORMAT TSV") || die "could not compare shard $p"
    [ -n "$found" ] || die "could not compare shard $p"
    outside=$((outside + urls - found))
done
rm -f "$WORK_DIR/relaion_en.native" "$WORK_DIR/natural.native"
[ "$outside" = 0 ] || die "$outside URLs of laion_natural are not in relaion_5b's en subset"
log "laion_natural: every URL is in relaion_5b's en subset"
