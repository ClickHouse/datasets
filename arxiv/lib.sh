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
# Everything from the bucket goes through the AWS CLI. ClickHouse's s3() can read requester-pays
# buckets too, with headers('x-amz-request-payer' = 'requester'), but the manifest used to be read
# that way and needed the credentials rendered into the server's config, where they expired. And the
# tarballs need the bytes on disk regardless: each member is a .gz that is *either* a TeX file or a
# tar of the whole submission, and telling them apart needs the decompressed bytes sniffed.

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

# arxiv_s3_ready - can we read the requester-pays bucket? Settles which credentials to use.
#
# The instance role first. It never expires, while common.sh exports DATASETS_AWS_PROFILE's
# Identity Center credentials, which last hours: from 2026-11-14 to 2026-12-22 the nightly update
# found none and skipped the full contents, although the writer's role (datasets-commoncrawl-read,
# read-only on other accounts' buckets) could read this bucket from 2026-12-03 on.
#
# The probe reads the bucket itself, because a role that exists need not be allowed to read it.
# The answer is exported: every --unit is a new process that sources config.env and so exports the
# profile's credentials again, and must drop them again without another probe.
arxiv_s3_ready() {
    if [ -z "${ARXIV_INSTANCE_ROLE:-}" ]; then
        if (arxiv_drop_credentials; arxiv_s3 head-object --key src/arXiv_src_manifest.xml) >/dev/null 2>&1; then
            export ARXIV_INSTANCE_ROLE=1
            log "S3: using the instance role"
        else
            export ARXIV_INSTANCE_ROLE=0
        fi
    fi
    if [ "$ARXIV_INSTANCE_ROLE" = 1 ]; then
        arxiv_drop_credentials
        return 0
    fi
    [ -n "${AWS_ACCESS_KEY_ID:-}" ] && [ -n "${AWS_SECRET_ACCESS_KEY:-}" ]
}

arxiv_drop_credentials() {
    unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN AWS_CREDENTIAL_EXPIRATION AWS_PROFILE
}

arxiv_s3() { aws s3api "$@" --bucket "$ARXIV_S3_BUCKET" --request-payer requester --region "$ARXIV_S3_REGION"; }

# arxiv_manifest <src|pdf> - the tarballs listed in arXiv's own manifest, as "key<TAB>bytes".
# Fetched on every run: new months are appended to it, and a copy kept from 2026-11-13 made
# everything published since look already loaded.
arxiv_manifest() {
    local kind="$1"
    local f="$STATE_DIR/manifest-$kind.xml"
    aws s3 cp --only-show-errors --request-payer requester --region "$ARXIV_S3_REGION" \
        "s3://$ARXIV_S3_BUCKET/$kind/arXiv_${kind}_manifest.xml" "$f.new" >&2 \
        || { warn "could not fetch the $kind manifest"; return 1; }
    mv "$f.new" "$f"
    python3 -c "
import xml.etree.ElementTree as ET
for f in ET.parse('$f').getroot().findall('file'):
    print('%s\t%s' % (f.findtext('filename',''), f.findtext('size','0')))"
}

# arxiv_load_tarball <key> - download one ~500 MB tarball, extract each paper's text-bearing
# source, insert, delete. Every byte is billed, so it is downloaded once and never kept.
# Exit 255 stops the whole run: that is the status xargs treats as fatal, and it is the right
# answer to an expired login. Thirteen thousand tarballs at four at a time will otherwise
# churn through the remaining queue failing every download in about a minute, turn a resumable
# six-hour job into a log full of warnings, and leave nothing to show which failure mattered.
arxiv_expired() {
    warn "$1"
    warn "run: aws sso login --profile ${DATASETS_AWS_PROFILE:-<your profile>}   then re-run this loader;"
    warn "it resumes from arxiv_tarballs, so nothing already fetched is fetched again."
    exit 255
}

arxiv_load_tarball() {
    local key="$1" dir rows err
    arxiv_s3_ready || die "AWS credentials are not set; see the README"
    # Before every tarball, not once at startup. The credentials an Identity Center role issues
    # last twelve hours and this job runs for six or more, so without this it authenticates
    # once and then watches its own session expire underneath it.
    [ "$ARXIV_INSTANCE_ROLE" = 1 ] || aws_creds_fresh 900 || arxiv_expired "AWS credentials expire within fifteen minutes and could not be renewed"
    dir="$WORK_DIR/$(basename "$key" .tar)"; rm -rf "$dir"; mkdir -p "$dir"
    if ! err="$(aws s3 cp --request-payer requester --region "$ARXIV_S3_REGION" \
            "s3://$ARXIV_S3_BUCKET/$key" "$dir/t.tar" 2>&1 >/dev/null)"; then
        rm -rf "$dir"
        case "$err" in
            *ExpiredToken*|*InvalidClientTokenId*|*"security token"*|*AccessDenied*)
                arxiv_expired "$key: $(printf '%s' "$err" | head -1 | cut -c1-140)" ;;
        esac
        warn "$key: download failed: $(printf '%s' "$err" | head -1 | cut -c1-120)"; return 1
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
