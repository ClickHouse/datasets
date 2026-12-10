#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 2000h
# Gaia DR4: every product in ESA's bulk-download repository - 142 tables, 498,263 Parquet files,
# 82 TB, 395 billion rows. See gaia/dr4/lib.sh for how a batch is made safe to interrupt.
#
#   GAIA_DR4_JOBS=4                batches loading at once (default 4)
#   GAIA_DR4_TABLES=dr4_vari_agn   only these tables (comma-separated); for smoke tests
#   GAIA_DR4_MAX_BATCHES=5         stop after this many batches; for smoke tests
#   GAIA_DR4_BATCH_BYTES=3e9       Parquet bytes per insert (default 3,000,000,000)
#   GAIA_DR4_BLOCK_BYTES=805306368 uncompressed bytes per inserted block; under 1 GiB so parts stay packed
#   GAIA_DR4_MAX_FAILURES=20       stop the run after this many failed batches
#   GAIA_DR4_DOWNLOAD_WAIT=7200    seconds a batch keeps retrying a failing download before it fails
#
# The dr4_files ledger makes every run resume where the last one stopped. DR4 has its own lock, so
# it loads alongside gaia/populate (DR3) rather than queueing behind it.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/dr4/lib.sh"

# One batch, run by the parent through xargs. Exit 255 makes xargs stop launching more, which is
# what happens once failures pass GAIA_DR4_MAX_FAILURES - a source that has started refusing turns
# into a stopped run, not a queue burnt through and a silently partial dataset.
if [ "${1:-}" = "--unit" ]; then
    f="$WORK_DIR/failures"
    if [ "$(wc -l < "$f" 2>/dev/null || echo 0)" -ge "${GAIA_DR4_MAX_FAILURES:-20}" ]; then
        exit 255
    fi
    dr4_load_batch "$2" && rm -f "$2" || { echo "$2" >> "$f"; exit 1; }
    exit 0
fi

ensure_prereqs clickhouse curl python3
create_tables
dr4_pack_tables
dr4_settle
: > "$WORK_DIR/failures"
n="$(dr4_plan)"
for p in $(find "$WORK_DIR/plan" -name '*.batch' -print0 | xargs -0 -r sed -n 's/^#product\t//p' | sort -u); do
    dr4_manifest "$p" > /dev/null || die "could not fetch ESA's md5 manifest for $p"
done
log "$n batches to load, ${GAIA_DR4_JOBS:-4} at a time"
if [ "$n" -gt 0 ]; then
    export DATASETS_NO_LOCK=1
    find "$WORK_DIR/plan" -name '*.batch' | sort | xargs -P "${GAIA_DR4_JOBS:-4}" -n 1 "$SCRIPT_PATH" --unit || true
fi
failed="$(wc -l < "$WORK_DIR/failures")"
log "$(dr4_q "SELECT count(), sum(rows) FROM \`$DB\`.\`$DR4_LEDGER\` FINAL" | awk '{printf "%d files, %d rows", $1, $2}') of DR4 loaded; $failed batch(es) failed this run"
[ "$failed" = 0 ]
