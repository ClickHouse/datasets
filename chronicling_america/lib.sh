# Chronicling America: the Library of Congress's digitised newspaper archive, 1756-1963.
#
# https://chroniclingamerica.loc.gov/ - no known copyright; see the README.
#
# 3,064 tarballs under /data/ocr/, one a digitisation batch, about 2.7 TB together. Only 2.8%
# of that is the OCR text: each page is stored twice, as ocr.txt and as ALTO XML with a box
# round every word, and the ALTO is 833 MB of the 857 MB in a typical batch. The text that
# comes out the other end is on the order of 70 GB, so the download is the whole cost of the
# job and the table is modest.
#
# The Library serves these fast - 169 MB/s on one connection, measured - so this runs two at a
# time and no more. It is a public institution giving away its own collection and there is no
# reason to take more than that; at this rate the whole archive is four or five hours.
#
# lbzip2 rather than bzcat for the same reason as courtlistener: one core does 7.7 MB/s, which
# would make 2.7 TB a four-day job. The tar is then read as a stream by convert.py.
#
# Resuming is from chronicling_america_batches, which is written after a batch's pages are in.
# The loader can be stopped and restarted freely.
#
# The newspaper titles are deliberately not loaded. The only bulk source for them is MARC XML
# under /data/bib/holdings/, the old JSON API now answers a Cloudflare challenge rather than
# JSON, and `lccn` resolves at https://www.loc.gov/item/<lccn>/ for anyone who wants the title.

CA_BASE="${CA_BASE:-https://chroniclingamerica.loc.gov/data/ocr}"
CA_JOBS="${CA_JOBS:-2}"
CA_PAUSE="${CA_PAUSE:-5}"
CA_UA="${CA_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"

# On 2026-11-07, 1,236 batches and 19 hours in, the whole of /data/ started answering
# HTTP 429 with `cf-mitigated: challenge` - Cloudflare bot protection rather than a rate
# limit, so there is no Retry-After to honour and no number of retries that gets through.
# What made it costly is that the run did not notice: each remaining batch spent its five
# retries, failed, and the run walked the rest of the queue the same way, so a transient
# block would have ended as a cheerful "done" with 60% of the archive missing.
#
# A worker that sees a 429 now writes this marker, every other worker reads it and exits
# without a request, and the parent turns it into a failed run. The load is resumable from
# the ledger, so the answer is to come back later, not to push harder.
ca_blocked_marker() { printf '%s/blocked' "$WORK_DIR"; }

# ca_batches -> every batch name in the archive, one a line.
#
# This dies rather than returning nothing. An empty listing and a complete load look the same
# downstream - both leave no pending batches - so a challenged directory would otherwise end
# the run with "0 batch(es) to load" and a clean exit, which is the same silent success the
# marker below exists to prevent.
ca_batches() {
    local html
    html="$(curl -fsS --max-time 180 -A "$CA_UA" "$CA_BASE/")" \
        || die "could not list $CA_BASE/ - the Library is not serving us"
    printf '%s' "$html" \
        | grep -oE 'href="[a-z0-9_]+\.tar\.bz2"' \
        | sed 's/href="//; s/\.tar\.bz2"//' | sort -u
}

# ca_pending -> the batches not yet in the ledger.
ca_pending() {
    local done_list all
    done_list="$(ch_query "SELECT batch FROM \`$DB\`.chronicling_america_batches FINAL ORDER BY batch FORMAT TSV")"
    all="$(ca_batches)"
    [ "$(grep -c . <<<"$all")" -ge 1000 ] \
        || die "the archive listing came back with only $(grep -c . <<<"$all") batch(es); refusing to treat that as the whole archive"
    comm -23 <(printf '%s\n' "$all") <(printf '%s\n' "$done_list" | sed '/^$/d' | sort)
}

# ca_one <batch> - download it, load its pages, record it, delete the tarball.
#
# The staging table is named after the batch because this runs several at a time; a shared
# <table>_staging would have two workers dropping each other's half-finished inserts.
ca_one() {
    local batch="$1" tb stage n stats pages bytes code
    [ -e "$(ca_blocked_marker)" ] && return 1
    tb="$WORK_DIR/$batch.tar.bz2"
    # No --retry-all-errors: a 429 retried five times is five more requests at exactly the
    # moment the server has said no. Transport errors are still worth a retry.
    code="$(curl -sS --max-time 3600 --retry 3 --retry-delay 10 \
         --speed-limit 10000 --speed-time 120 -w '%{http_code}' \
         -A "$CA_UA" -o "$tb" "$CA_BASE/$batch.tar.bz2" 2>/dev/null)" || code="${code:-000}"
    if [ "$code" != "200" ]; then
        rm -f "$tb"
        case "$code" in
            429|403|503) : > "$(ca_blocked_marker)"
                          warn "$batch: HTTP $code from the Library; stopping the run" ;;
            *)            warn "$batch: download failed (HTTP $code)" ;;
        esac
        return 1
    fi
    [ -s "$tb" ] || { warn "$batch: nothing downloaded"; rm -f "$tb"; return 1; }

    stage="$(create_staging chronicling_america_pages "ca_stage_$batch")"
    stats="$WORK_DIR/$batch.stats"
    if ! lbzip2 -dc "$tb" 2>/dev/null \
         | python3 "$DATASET_DIR/convert.py" "$batch" 2>"$stats" \
         | ch --max_insert_block_size=4096 \
              --query "INSERT INTO \`$DB\`.\`$stage\` FORMAT TSV"; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`"
        rm -f "$tb" "$stats"; warn "$batch: the load failed"; return 1
    fi
    n="$(ch_query "SELECT count() FROM \`$DB\`.\`$stage\`")"
    pages="$(sed -nE 's/.*pages=([0-9]+).*/\1/p' "$stats")"
    bytes="$(sed -nE 's/.*bytes=([0-9]+).*/\1/p' "$stats")"
    rm -f "$tb" "$stats"

    # A batch with no pages at all is a download that went wrong, not a real empty batch.
    if [ "${n:-0}" -eq 0 ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`"; warn "$batch: no pages"; return 1
    fi
    if [ "$n" != "${pages:-0}" ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`"
        warn "$batch: parsed $pages pages but inserted $n"; return 1
    fi
    append_from_staging chronicling_america_pages "$stage"
    ch_query "INSERT INTO \`$DB\`.chronicling_america_batches (batch, pages, text_bytes) VALUES ('$batch', $pages, ${bytes:-0})"
    log "$batch: $(printf "%'d" "$n") pages"
    sleep "$CA_PAUSE"
}

# ca_backfill [<limit>] - every pending batch, CA_JOBS at a time.
#
# The workers are separate invocations of populate/run.sh --batch, driven by xargs, which is
# the same shape textusenet uses: a batch that fails takes only itself down, and the ledger
# means a re-run picks up exactly what is missing.
ca_backfill() {
    local limit="${1:-0}" list
    list="$WORK_DIR/pending.txt"; mkdir -p "$WORK_DIR"
    rm -f "$(ca_blocked_marker)"
    ca_pending > "$list"
    [ "$limit" -gt 0 ] && { head -n "$limit" "$list" > "$list.cut"; mv "$list.cut" "$list"; }
    log "$(wc -l < "$list") batch(es) to load, $CA_JOBS at a time"
    [ -s "$list" ] || return 0
    # The workers inherit this run's lock descriptor, and flock follows the descriptor rather
    # than the process - a worker that kept it would hold the dataset locked after the parent
    # had gone. DATASETS_NO_LOCK makes each one close the inherited one on startup.
    export DATASETS_NO_LOCK=1
    xargs -P "$CA_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --batch < "$list" || true
    local loaded; loaded="$(ch_query "SELECT count() FROM \`$DB\`.chronicling_america_batches FINAL")"
    log "$(table_rows chronicling_america_pages) pages from $loaded batches"
    if [ -e "$(ca_blocked_marker)" ]; then
        rm -f "$(ca_blocked_marker)"
        die "the Library of Congress refused the download (Cloudflare challenge on /data/).
     $loaded batch(es) are loaded and recorded; the rest are untouched. Re-run later
     to continue from the ledger - do not raise CA_JOBS to make up the time."
    fi
    log "done"
}
