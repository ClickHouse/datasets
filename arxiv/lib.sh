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
# The harvester writes closed batch files and the token that follows each one; this inserts a
# batch and only then adopts its token. That ordering is the whole point: the checkpoint can
# never run ahead of what is stored, so an interruption redoes a batch rather than skipping it.
#
# The previous shape streamed to one file and rotated it with mv. The harvester kept its
# descriptor on the renamed inode, the rotated file was deleted after its insert, and everything
# after the first batch went to a deleted file - 30,000 records lost while the token advanced
# past them. Do not reintroduce a rotation the writer does not know about.
arxiv_harvest() {
    local t="$1" tok batchdir="$WORK_DIR/batches" pid b n=0
    rm -rf "$batchdir"; mkdir -p "$batchdir"
    tok="$(state_get resumption-token '')"
    [ -z "$tok" ] && log "starting a fresh harvest" || log "resuming from a saved resumption token"

    if [ -n "$tok" ]; then
        python3 "$DATASET_DIR/harvest.py" "$batchdir" --token "$tok" > /dev/null 2> "$WORK_DIR/harvest.err" &
    else
        python3 "$DATASET_DIR/harvest.py" "$batchdir" > /dev/null 2> "$WORK_DIR/harvest.err" &
    fi
    pid=$!

    consume() {
        local f
        for f in "$batchdir"/batch-*.jsonl; do
            [ -e "$f" ] || continue
            if ch --query "INSERT INTO \`$DB\`.\`$t\` FORMAT JSONEachRow" < "$f"; then
                # Adopt the token only after the rows are in.
                [ -s "${f%.jsonl}.token" ] && state_set resumption-token "$(cat "${f%.jsonl}.token")"
                rm -f "$f" "${f%.jsonl}.token"
                n=$((n+1))
            else
                warn "batch $(basename "$f") failed to insert; leaving it for the next pass"
                return 1
            fi
        done
    }

    while kill -0 "$pid" 2>/dev/null; do
        sleep 30
        consume || true
        [ "$n" -eq 0 ] || log "$(table_rows "$t") papers so far ($n batches)"
    done
    wait "$pid" || warn "the harvester exited non-zero; see $WORK_DIR/harvest.err"
    consume || true

    if [ -z "$(state_get resumption-token '')" ] || ! grep -q 'BATCH' "$WORK_DIR/harvest.err"; then
        :
    fi
    tok="$(state_get resumption-token '')"
    if [ -z "$tok" ]; then
        log "harvest complete: $(table_rows "$t") papers"
    else
        log "harvest paused at a saved token; rerun to continue ($(table_rows "$t") papers so far)"
    fi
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
