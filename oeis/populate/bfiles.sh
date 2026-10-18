#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# The complete OEIS: every term of every b-file. 218,086 files, 29 GB, roughly a hundred times
# the terms the entries themselves carry.
#
#   OEIS_BFILE_SECONDS=18000 time budget for this run (default five hours)
#   OEIS_BFILE_PAUSE=15      seconds between requests; may only be raised above robots.txt
#   OEIS_BFILE_SLICES=2      stop after this many slices this run
#   OEIS_BFILE_ONLY=A000     just this slice
#   OEIS_BFILE_REDO=1        ignore the ledger
#
# TWENTY-FIVE DAYS, AND THAT IS THE CORRECT ANSWER. There is no bulk download for the b-files -
# the git export carries only Git LFS pointers - so every one of the 218,086 files is an HTTP
# request to oeis.org, and oeis.org's robots.txt says:
#
#     User-Agent: *
#     Crawl-Delay: 10
#
# Ten seconds between requests, in total rather than per connection. 218,086 x 10s is 25 days.
# The concurrency is fixed at one in the library and cannot be configured up; the delay is read
# from robots.txt at run time so that it follows the Foundation's wishes rather than mine.
#
# The first version of this ran two workers a third of a second apart and was answered with HTTP
# 429 - sixty times too fast. It also treated the 429 as a missing file and carried on, which
# would have written slices to the ledger with sequences silently absent. Both are fixed: the
# rate is the published one, and a rate limit now abandons the slice rather than recording a
# hole as data.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--slice" ]; then
    oeis_load_bfile_slice "$2"
    exit $?
fi

ensure_prereqs clickhouse curl wget python3
create_tables

# The manifest says which sequences have a b-file and how big each one is, built from the LFS
# pointers in the git export - 207 MB from GitHub, not from oeis.org.
tar="$WORK_DIR/oeisdata.tar.gz"
[ -s "$tar" ] || fetch "$OEIS_TARBALL" "$tar" || die "the OEIS export could not be downloaded"
man="$(oeis_bfile_manifest "$tar" "$WORK_DIR/bfile-manifest.tsv")"
log "$(wc -l < "$man") b-file(s) in the export, $(numfmt --to=iec "$(awk -F'\t' '{s+=$2} END{print s}' "$man")") in total"

done_f="$WORK_DIR/bfiles-loaded.txt"
ch_query "SELECT prefix FROM \`$DB\`.oeis_bfiles_loaded FINAL" 2>/dev/null | sort -u > "$done_f" || : > "$done_f"
[ "${OEIS_BFILE_REDO:-0}" = 1 ] && : > "$done_f"

# One slice per thousand A-numbers, which is how the export groups its supporting files and how
# the ledger records what has been fetched.
slices="$WORK_DIR/bfile-slices.txt"; : > "$slices"
awk -F'\t' '{printf "A%03d\n", int($1/1000)}' "$man" | sort -u | while read -r p; do
    [ -z "${OEIS_BFILE_ONLY:-}" ] || [ "$p" = "$OEIS_BFILE_ONLY" ] || continue
    grep -qx "$p" "$done_f" && continue
    echo "$p" >> "$slices"
done

n="$(wc -l < "$slices")"
[ "$n" -gt 0 ] || { log "every slice is already loaded"; exit 0; }
if [ -n "${OEIS_BFILE_SLICES:-}" ]; then
    head -"$OEIS_BFILE_SLICES" "$slices" > "$slices.run"
    mv "$slices.run" "$slices"
    n="$(wc -l < "$slices")"
fi
# The effective delay, not the override: OEIS_BFILE_PAUSE is 0 by default, meaning "whatever
# robots.txt asks for", and logging the 0 makes it look as though there is no delay at all.
log "$n slice(s) this run, $OEIS_BFILE_JOBS at a time, $(oeis_crawl_delay)s between requests (from robots.txt)"

export DATASETS_NO_LOCK=1
xargs -P "$OEIS_BFILE_JOBS" -L1 "$DATASET_DIR/populate/bfiles.sh" --slice < "$slices" || true

log "done: $(table_rows oeis_bfiles) b-file terms across $(table_rows oeis_bfiles_loaded) slice(s)"
