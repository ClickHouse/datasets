# arXiv: every paper's metadata and abstract, and the authors' own source for the full contents.
#
# Two sources, with very different terms.
#
# Metadata and abstracts come from OAI-PMH at export.arxiv.org. Free, complete, and the route
# arXiv asks bulk users to take. ~2.8 million papers at ~1,300 per page.
#
# Full contents come from the `arxiv` S3 bucket in us-east-1, which is a **requester-pays**
# bucket: roughly 11 TB of source tarballs and every byte is billed to whoever downloads it.
# arXiv states plainly that the corpus must not be crawled off the website, so there is no free
# alternative, and the loader will not start without credentials. See the README.
#
# ClickHouse's s3() cannot read it: there is no setting to send x-amz-request-payer, which
# system.settings confirms (nothing matching %request_payer%). The AWS CLI can, so the tarballs
# are fetched with `aws s3 cp --request-payer requester` and read from there.

ARXIV_OAI="${ARXIV_OAI:-https://export.arxiv.org/oai2}"
ARXIV_S3_BUCKET="${ARXIV_S3_BUCKET:-arxiv}"
ARXIV_S3_REGION="${ARXIV_S3_REGION:-us-east-1}"
# Metadata rows per INSERT. One page is 1,300 rows, so this batches ~20 pages into a part.
ARXIV_BATCH="${ARXIV_BATCH:-25000}"
# Source tarballs in flight. Each is ~500 MB and billed, so this is deliberately small: the cost
# of a mistake here is money, not just time.
ARXIV_S3_JOBS="${ARXIV_S3_JOBS:-4}"

# arxiv_harvest <table> - OAI-PMH into arxiv_papers, resuming from the saved resumption token.
#
# The token is checkpointed after every page. arXiv's tokens expire (the server tells us when),
# so a run that stops for longer than that restarts from the beginning - which is why the token
# file records its expiry alongside it and the loader says so rather than silently re-harvesting.
arxiv_harvest() {
    local t="$1" tok tokfile="$STATE_DIR/resumption-token" rows
    tok="$(state_get resumption-token '')"
    if [ -n "$tok" ]; then
        log "resuming from a saved resumption token"
    else
        log "starting a fresh harvest"
    fi
    local fifo="$WORK_DIR/harvest.jsonl"
    : > "$fifo"
    if [ -n "$tok" ]; then
        python3 "$DATASET_DIR/harvest.py" --token "$tok" > "$fifo" 2> "$WORK_DIR/harvest.err" &
    else
        python3 "$DATASET_DIR/harvest.py" > "$fifo" 2> "$WORK_DIR/harvest.err" &
    fi
    local pid=$!
    # Insert as it arrives rather than after: a full harvest is hours and nothing should be lost
    # to an interruption near the end.
    while kill -0 "$pid" 2>/dev/null; do
        sleep 60
        if [ -s "$fifo" ]; then
            mv "$fifo" "$fifo.batch"; : > "$fifo"
            ch --query "INSERT INTO \`$DB\`.\`$t\` FORMAT JSONEachRow" < "$fifo.batch" \
                && rm -f "$fifo.batch" || warn "a metadata batch failed to insert"
            tok="$(grep -oP '(?<=^TOKEN\t).*' "$WORK_DIR/harvest.err" | tail -1)"
            [ -z "$tok" ] || state_set resumption-token "$tok"
            log "$(table_rows "$t") papers so far"
        fi
    done
    wait "$pid" || warn "the harvester exited non-zero; see $WORK_DIR/harvest.err"
    if [ -s "$fifo" ]; then
        ch --query "INSERT INTO \`$DB\`.\`$t\` FORMAT JSONEachRow" < "$fifo" || warn "final batch failed"
    fi
    tok="$(grep -oP '(?<=^TOKEN\t).*' "$WORK_DIR/harvest.err" | tail -1)"
    if [ -z "$tok" ]; then
        state_set resumption-token ''
        log "harvest complete: $(table_rows "$t") papers"
    else
        state_set resumption-token "$tok"
        log "harvest paused with a token saved; rerun to continue"
    fi
    rm -f "$fifo" "$fifo.batch"
}

# ---------------------------------------------------------------- full contents, from S3

# arxiv_s3_ready - do we have credentials for the requester-pays bucket?
arxiv_s3_ready() {
    [ -n "${AWS_ACCESS_KEY_ID:-}" ] && [ -n "${AWS_SECRET_ACCESS_KEY:-}" ]
}

arxiv_s3() { aws s3api "$@" --bucket "$ARXIV_S3_BUCKET" --request-payer requester --region "$ARXIV_S3_REGION"; }

# arxiv_manifest <src|pdf> - the tarballs listed in arXiv's own manifest, as "key<TAB>bytes".
arxiv_manifest() {
    local kind="$1" f="$STATE_DIR/manifest-$kind.xml"
    if [ ! -s "$f" ]; then
        aws s3 cp --request-payer requester --region "$ARXIV_S3_REGION" \
            "s3://$ARXIV_S3_BUCKET/$kind/arXiv_${kind}_manifest.xml" "$f" >/dev/null \
            || die "could not fetch the $kind manifest; check AWS credentials and that the bucket is requester-pays"
    fi
    python3 -c "
import xml.etree.ElementTree as ET
for f in ET.parse('$f').getroot().findall('file'):
    print('%s\t%s' % (f.findtext('filename',''), f.findtext('size','0')))"
}

# arxiv_load_tarball <key> - download one ~500 MB tarball, extract each paper's text-bearing
# source, insert, delete. Every byte is billed, so it is downloaded once and never kept.
arxiv_load_tarball() {
    local key="$1" dir rows
    arxiv_s3_ready || die "AWS credentials are not set; see the README"
    dir="$WORK_DIR/$(basename "$key" .tar)"; rm -rf "$dir"; mkdir -p "$dir"
    if ! aws s3 cp --request-payer requester --region "$ARXIV_S3_REGION" \
            "s3://$ARXIV_S3_BUCKET/$key" "$dir/t.tar" >/dev/null 2>&1; then
        warn "$key: download failed"; rm -rf "$dir"; return 1
    fi
    python3 "$DATASET_DIR/extract.py" "$dir/t.tar" "$key" > "$dir/rows.jsonl" 2>/dev/null \
        || { warn "$key: extraction failed"; rm -rf "$dir"; return 1; }
    if [ -s "$dir/rows.jsonl" ]; then
        ch --query "INSERT INTO \`$DB\`.arxiv_text FORMAT JSONEachRow" < "$dir/rows.jsonl" \
            || { warn "$key: insert failed"; rm -rf "$dir"; return 1; }
    fi
    rows=$(wc -l < "$dir/rows.jsonl")
    ch_query "INSERT INTO \`$DB\`.arxiv_tarballs (key, kind, yymm, size_bytes, papers_loaded)
              VALUES ('$key', '${key%%/*}', '$(basename "$key" | cut -d_ -f3)',
                      $(stat -c %s "$dir/t.tar" 2>/dev/null || echo 0), ${rows:-0})" >/dev/null 2>&1
    rm -rf "$dir"
    log "$key: $rows papers"
}
