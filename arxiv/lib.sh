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
# ClickHouse's s3() reads requester-pays buckets directly - the header is a table-function
# argument, not a setting:
#
#   s3(url, key, secret, headers('x-amz-request-payer' = 'requester'))
#
# though the credentials belong in an endpoint-scoped server config rather than in the query -
# see arxiv_install_s3_config - which carries the header too.
#
# (src/TableFunctions/TableFunctionObjectStorage.cpp, "Accessing requester-pays buckets".)
# Searching system.settings for %request_payer% finds nothing and proves nothing; this was
# written up as "ClickHouse cannot read it" on that basis, which was wrong.
#
# The manifest is read that way. The tarballs are still fetched with the AWS CLI, for a different
# reason: each member is a .gz that is *either* a TeX file or a tar of the whole submission, and
# telling them apart needs the decompressed bytes sniffed. That is two levels of nesting with a
# format decision in the middle, which no table function expresses - so Python needs the bytes on
# disk regardless of who fetched them.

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

# arxiv_install_s3_config - endpoint-scoped credentials *and* the requester-pays header, so that
# neither ever appears in a query.
#
# Passing the secret as an s3() argument puts it in system.query_log, in any error the server
# prints, and in the shell history of whoever ran it. That happened once in this repository with
# a GCP key and cost a rotation; the same mistake was one line away here. An <header> entry in
# the endpoint config carries x-amz-request-payer, so the loader names no credential and sets no
# header at the call site.
# The session_token line appears only when there is one. An IAM user's key has none; an
# Identity Center role's temporary credentials are useless without it, and ClickHouse rejects
# the request with SignatureDoesNotMatch rather than saying so.
arxiv_install_s3_config() {
    local dst=/etc/clickhouse-server/config.d/arxiv-s3.yaml
    arxiv_s3_ready || return 0
    $SUDO tee "$dst" >/dev/null <<YAML
# Generated by arxiv/lib.sh from AWS_* in config.env. Contains a secret: not for the repository.
s3:
  arxiv_requester_pays:
    endpoint: 'https://${ARXIV_S3_BUCKET}.s3.${ARXIV_S3_REGION}.amazonaws.com/'
    access_key_id: '${AWS_ACCESS_KEY_ID}'
    secret_access_key: '${AWS_SECRET_ACCESS_KEY}'${AWS_SESSION_TOKEN:+
    session_token: '${AWS_SESSION_TOKEN}'}
    header: 'x-amz-request-payer: requester'
YAML
    $SUDO chown root:clickhouse "$dst"; $SUDO chmod 0640 "$dst"
    ch_query "SYSTEM RELOAD CONFIG" >/dev/null
}

arxiv_s3() { aws s3api "$@" --bucket "$ARXIV_S3_BUCKET" --request-payer requester --region "$ARXIV_S3_REGION"; }

# arxiv_manifest <src|pdf> - the tarballs listed in arXiv's own manifest, as "key<TAB>bytes".
# Read through ClickHouse with the requester-pays header, as LineAsString because the manifest is
# XML and no format infers from that.
#
# The header goes at the call site even though the endpoint config declares one, and both are
# needed: the config's `header:` reaches the GET and not the HEAD that s3() makes first to
# size the object, so the whole thing failed with
#
#   Code: 499. Failed to get object info for key src/arXiv_src_manifest.xml ... 403
#
# which reads like a credentials problem and is not - the same credentials list the bucket from
# the CLI. headers() at the call site covers both requests. The credentials still come from the
# config and are still absent from the query, which is the part that must not change: a secret
# in a query is a secret in system.query_log.
arxiv_manifest() {
    local kind="$1"
    local f="$STATE_DIR/manifest-$kind.xml"
    if [ ! -s "$f" ]; then
        arxiv_install_s3_config
        ch_query "SELECT line FROM s3('https://$ARXIV_S3_BUCKET.s3.$ARXIV_S3_REGION.amazonaws.com/$kind/arXiv_${kind}_manifest.xml',
                      LineAsString, headers('x-amz-request-payer' = 'requester')) FORMAT TSVRaw" > "$f" \
            || die "could not fetch the $kind manifest; check AWS credentials"
    fi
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
    aws_creds_fresh 900 || arxiv_expired "AWS credentials expire within fifteen minutes and could not be renewed"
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
