#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 60d
# Loads FineWeb from Hugging Face (HuggingFaceFW/fineweb), every data/<dump>/*.parquet file at a pinned revision, one deduplicated insert per file with a ledger.
#
# WHY NOT THE CLOUD COPY. The ClickHouse Cloud service in AI_CH_* (config.env) holds a
# default.fineweb, and copying it was the first plan. Compared config by config with Hugging
# Face's row counts on 2026-12-02 it is 87 complete snapshots of 110: sixteen are partial
# (CC-MAIN-2024-51 has 7% of its rows, 2023-40 31%), seven are absent (CC-MAIN-2020-34 and all six
# of 2025), and it also holds half of `sample-350BT`, which repeats rows of the snapshots - 89% of
# a sample of it were found again in their own dump. The source is Hugging Face, immutable at a
# commit, at ~185 MB/s per connection, so the load goes to it directly and takes all of it.
#
# The rate is set by the insert, not the download: one single-threaded insert with the text index
# runs at ~30 MB/s of rows (measured on 1 M rows: 47 s without the index, 97 s with), so a 2.15 GB
# file - a million pages, ~3 GiB of text - is ~2-3 minutes, and FINEWEB_PARALLEL of them run at once.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$REPO_ROOT/lib/hf-import.sh"
ensure_prereqs clickhouse curl python3
create_tables

HF_REPO=HuggingFaceFW/fineweb
HF_REVISION="${FINEWEB_REVISION:-9bb295ddab0e05d785b879661af7260fed5140fc}"
HF_FILES='^data/CC-MAIN-[0-9]{4}-[0-9]{2}/[^/]+\.parquet$'
HF_DST=fineweb
HF_LEDGER=fineweb_files
HF_STRUCTURE='text String, id String, dump String, url String, date String, file_path String, language String, language_score Float64, token_count Int64'
# Every id is '<urn:uuid:...>' and every date 'YYYY-MM-DDTHH:MM:SSZ' - checked over all 23.5 B rows
# of the Cloud copy - and both conversions throw on anything else rather than writing a zero.
HF_SELECT="$(hf_domain_sql url) AS domain, url, dump,
    parseDateTime(date, '%Y-%m-%dT%H:%i:%sZ', 'UTC') AS date,
    toUUID(extract(id, '^<urn:uuid:([0-9a-f-]{36})>\$')) AS id,
    text, language, language_score, accurateCast(token_count, 'UInt32') AS token_count, file_path"
# ~3 KiB a row: 256 Ki rows is a part of ~800 MiB, under the 1 GiB packed-part threshold.
HF_BLOCK_ROWS="${FINEWEB_BLOCK_ROWS:-262144}"

hf_prepare
hf_plan
hf_run "${FINEWEB_PARALLEL:-6}" || die "not every file is loaded; re-run to continue"
hf_verify "${FINEWEB_EXPECTED_ROWS:-25886364489}"
