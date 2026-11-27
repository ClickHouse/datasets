#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 72h
# Loads MerkleMap's DNS records database - one 41 GiB xz file of JSON lines, 417.6 GiB unpacked,
# one line per hostname - into merklemap_dns, one row per (hostname, record type) asked.
#
# MerkleMap only serves the file to signed-in users now (the download answers 401 without a
# session), so the copy we load from is raw/merklemap/<file> in R2, which this script fills the
# first time from MERKLEMAP_SOURCE, an scp-style path to a copy fetched while signed in.
#
# The stream is cut into chunks of MERKLEMAP_CHUNK_LINES hostnames. Each chunk is staged in a table
# of its own, its row count checked against a second, independent count of the source, recorded in
# merklemap_loads, and only then moved into merklemap_dns; see merklemap_loads.sql for why that
# order makes a re-run safe at any point. A re-run decompresses from the start again and skips the
# chunks already done, which costs only decompression.
#
#   MERKLEMAP_CHUNK_LINES=10000000   hostnames per chunk; never change it mid-load
#   MERKLEMAP_MAX_CHUNKS=            stop after this many chunks (smoke tests only)
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

: "${MERKLEMAP_FILE:=merklemap_dns_records_database_25_10_2024.jsonl.xz}"
: "${MERKLEMAP_SIZE:=44043903168}"
FILE="$MERKLEMAP_FILE"
SIZE="$MERKLEMAP_SIZE"
RAW_KEY="$(r2_raw_prefix "$FILE")"
: "${MERKLEMAP_SOURCE:=ubuntu@18.195.122.215:marketing-etl/merklemap/$FILE}"
: "${MERKLEMAP_CHUNK_LINES:=10000000}"
T="\`$DB\`.merklemap_dns"
L="\`$DB\`.merklemap_loads"

# One result per row. The throwIf stops the load on any shape the scan of the source did not show:
# a result that is neither success nor error, a query whose name is not the hostname, a record
# that is not a string (JSONExtract would turn it into '' in silence), or a key the Map lost.
TRANSFORM="
SELECT
    cutToFirstSignificantSubdomain(hostname) AS domain,
    hostname,
    type,
    parseDateTime64BestEffort(JSONExtractString(body, 'query_timestamp'), 9, 'UTC') AS query_time,
    JSONExtractString(body, 'error') AS error,
    rec[type] AS values,
    rec['CNAME'] AS cname,
    mapFilter((k, v) -> k NOT IN (type, 'CNAME'), rec) AS other
FROM
(
    SELECT
        JSONExtractString(line, 'hostname') AS hostname,
        arrayJoin(JSONExtractArrayRaw(line, 'results')) AS r,
        JSONHas(r, 'success') AS ok,
        JSONExtractRaw(r, if(ok, 'success', 'error')) AS body,
        JSONExtractString(body, 'query') AS q,
        extract(q, ' IN ([A-Z0-9]+)\$') AS type,
        JSONExtractRaw(body, 'records') AS rec_raw,
        JSONExtract(rec_raw, 'Map(String, Array(String))') AS rec,
        throwIf(NOT (ok OR JSONHas(r, 'error')) OR type = '' OR hostname = ''
                OR trimRight(substring(q, 1, length(q) - length(type) - 4), '.') != trimRight(hostname, '.')
                OR arrayExists(k -> arrayExists(e -> JSONType(e) != 'String', JSONExtractArrayRaw(rec_raw, k)), JSONExtractKeys(rec_raw))
                OR length(JSONExtractKeys(rec_raw)) != length(mapKeys(rec)),
                'merklemap: a result of a shape the loader does not know') AS _check
    FROM file('@CHUNK@', LineAsString, 'line String')
)"

# merklemap_chunk <n> <file>: stage, verify, record, move. Called by the chunker below.
merklemap_chunk() {
    local n="$1" f="$2" s="merklemap_dns_stage_$1" counts lines results empty rows
    counts="$(ch_local --query "
        SELECT count(), sum(length(JSONExtractArrayRaw(line, 'results'))),
               countIf(length(JSONExtractArrayRaw(line, 'results')) = 0)
        FROM file('$f', LineAsString, 'line String')" --output-format TSVRaw)"
    read -r lines results empty <<<"$counts"
    [ -n "$results" ] || die "chunk $n: could not count the source"
    create_staging merklemap_dns "$s" >/dev/null
    CH_INSERT_ARGS=(--max_insert_threads 4)
    ch_insert_local "$s" "${TRANSFORM//@CHUNK@/$f}"
    rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$s\`")"
    [ "$rows" = "$results" ] || die "chunk $n: staged $rows rows, the source has $results results"
    ch_query "INSERT INTO $L (chunk, lines, results, empty_hosts, rows) VALUES ($n, $lines, $results, $empty, $rows)"
    append_from_staging merklemap_dns "$s"
    log "chunk $n: $lines hostnames, $rows rows, $empty hostname(s) without results"
}

if [ "${1:-}" = --chunk ]; then
    merklemap_chunk "$2" "$3"
    exit $?
fi

ensure_prereqs clickhouse curl
create_tables

# The source, once, into R2; then from R2 to a local copy for the load.
SRC="$WORK_DIR/$FILE"
if [ "$(stat -c %s "$SRC" 2>/dev/null || echo 0)" != "$SIZE" ]; then
    if r2_configured && r2_exists "$RAW_KEY"; then
        log "fetching $RAW_KEY from R2"
        r2_download "$RAW_KEY" "$SRC"
    else
        log "fetching $FILE from $MERKLEMAP_SOURCE"
        # That host takes only the forwarded SSH agent of an interactive login, so a load under
        # systemd or cron is refused - and would retry for ever. Five attempts, then say what to do.
        tries=0
        until rsync -a --partial --timeout=300 -e "ssh -o BatchMode=yes" "$MERKLEMAP_SOURCE" "$SRC"; do
            tries=$((tries + 1))
            [ "$tries" -lt 5 ] || die "cannot fetch $MERKLEMAP_SOURCE; copy it to $SRC from a login with SSH access, then re-run"
            warn "rsync failed; retrying in 60 s"; sleep 60
        done
    fi
    [ "$(stat -c %s "$SRC")" = "$SIZE" ] || die "$SRC is $(stat -c %s "$SRC") bytes, expected $SIZE"
fi
if ! r2_configured; then
    warn "R2 not configured; not mirroring $FILE"
elif ! r2_exists "$RAW_KEY"; then
    log "mirroring $FILE to $RAW_KEY"
    r2_upload "$SRC" "$RAW_KEY"
fi

# Chunks recorded but still holding a staging table died between the ledger row and the drop:
# finish the move (it is a no-op on a staging table already emptied).
for n in $(ch_query "SELECT chunk FROM $L FINAL ORDER BY chunk"); do
    if table_exists "merklemap_dns_stage_$n"; then
        log "chunk $n: finishing its move"
        append_from_staging merklemap_dns "merklemap_dns_stage_$n"
    fi
done
DONE="$WORK_DIR/done.txt"
ch_query "SELECT chunk FROM $L FINAL ORDER BY chunk" > "$DONE"

# The chunker: exactly MERKLEMAP_CHUNK_LINES lines per chunk, one chunk at a time, stop at the
# first failure. A chunk already done is counted through, not written. (split --filter is not this:
# it runs two filters at once and carries on past a failed one.)
#
# The program goes in with -c, not as a heredoc on `python3 -`: a heredoc is stdin, and stdin is
# where the data comes in. That version read an empty stream and reported success with 0 rows.
CHUNKER="$(cat <<'PY'
import os, subprocess, sys
per, done_file, work, script, max_chunks = int(sys.argv[1]), sys.argv[2], sys.argv[3], sys.argv[4], int(sys.argv[5])
done = {int(x) for x in open(done_file).read().split()}
inp = sys.stdin.buffer
buf = b''
eof = False
open_line = False   # the last bytes written ended inside a line

def take(n, out):
    """Moves up to n lines from the stream to out (a file or None); returns the lines moved."""
    global buf, eof, open_line
    got = 0
    while got < n:
        if not buf:
            if eof:
                break
            buf = inp.read(1 << 24)
            if not buf:
                eof = True
                if open_line:         # the file's last line has no newline: close it
                    if out: out.write(b'\n')
                    open_line = False
                    got += 1
                break
        c = buf.count(b'\n')
        if got + c < n or (got + c == n and buf.endswith(b'\n')):
            if out: out.write(buf)
            got += c
            open_line = not buf.endswith(b'\n')
            buf = b''
            continue
        pos = -1
        for _ in range(n - got):
            pos = buf.index(b'\n', pos + 1)
        if out: out.write(buf[:pos + 1])
        buf = buf[pos + 1:]
        open_line = False
        got = n
    return got

n = 0
seen = 0
while True:
    n += 1
    if max_chunks and n > max_chunks:
        break
    if n in done:
        got = take(per, None)
        seen += got
        if got == 0:
            break
        continue
    path = os.path.join(work, 'chunk.jsonl')
    with open(path, 'wb') as out:
        got = take(per, out)
    seen += got
    if got == 0:
        os.unlink(path)
        break
    # stdin is the stream: a chunk must not inherit it, or anything in it that reads stdin eats
    # the lines of the chunks that follow.
    rc = subprocess.call(['bash', script, '--chunk', str(n), path], stdin=subprocess.DEVNULL,
                         env=dict(os.environ, DATASETS_NO_LOCK='1'))
    os.unlink(path)
    if rc != 0:
        sys.exit('chunk %d failed with exit code %d' % (n, rc))
    if got < per:
        break
if seen == 0:
    sys.exit('the stream held no lines at all')
with open(os.path.join(work, 'lines-read.txt'), 'w') as f:
    print(seen, file=f)
PY
)"
log "loading; $(wc -l < "$DONE") chunk(s) already done are skipped"
set +e
xz -T0 -dc "$SRC" | python3 -I -c "$CHUNKER" "$MERKLEMAP_CHUNK_LINES" "$DONE" "$WORK_DIR" "$SCRIPT_PATH" "${MERKLEMAP_MAX_CHUNKS:-0}"
st=("${PIPESTATUS[@]}")
set -e
[ "${st[1]}" = 0 ] || die "the load stopped (exit ${st[1]})"
# A smoke test stops early and xz dies of SIGPIPE; otherwise xz must have read the file to the end.
[ "${st[0]}" = 0 ] || [ -n "${MERKLEMAP_MAX_CHUNKS:-}" ] || die "xz failed (exit ${st[0]})"
if [ -z "${MERKLEMAP_MAX_CHUNKS:-}" ]; then
    read_lines="$(cat "$WORK_DIR/lines-read.txt")"
    ledger_lines="$(ch_query "SELECT sum(lines) FROM $L FINAL")"
    [ "$read_lines" = "$ledger_lines" ] \
        || die "the file has $read_lines lines and the ledger accounts for $ledger_lines"
fi

log "merklemap_dns: $(ch_query "SELECT formatReadableQuantity(count()) FROM $T") rows from $(ch_query "SELECT count() FROM $L FINAL") chunks"
