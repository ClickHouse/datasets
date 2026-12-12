#!/usr/bin/env bash
# Starts the ClickHouse that serves the website - the "reader": a second server, separate from
# the writer, which attaches the published database read-only and anonymously and answers the
# handlers installed by site/install-handlers.sh.
#
#   infra/reader/run.sh             start it, or say it is already up
#   infra/reader/run.sh --restart   stop it and start it again
#   infra/reader/run.sh --status    report and exit
#
# There was no script for this until 2026-11-16, when the server turned out to have been started
# by hand from somebody's shell: a login on that session took it with it, the website went down,
# and nothing in the repository said how to bring it back. Its log ends mid-sentence with no
# shutdown line, which is what being killed rather than stopped looks like.
#
# `setsid` is the point of the file. In its own session the server cannot be taken down by a
# terminal closing, a login, or any other signal sent to a process group it is no longer in.
#
# A restart is also the reliable way to pick up a publish: it rebuilds every disk's object list
# from scratch, where a DETACH/ATTACH of one table can be served a stale listing - see the note
# on the metadata cache in lib/publish.sh.
#
# config.d/ beside the config file carries the local overrides; no-store-gc.yaml is the one that
# stops ClickHouse's store/ garbage collector from hiding site.assets, which it did on two
# consecutive days and which would have deleted it thirty days later. The copy in
# infra/reader/config.d/ here is the source of truth - see
# docs/issue-store-gc-hides-live-table-under-async-load.md.
set -euo pipefail

CONFIG="${READER_CONFIG:-/home/ubuntu/work/reader-server/config.yaml}"
# The reader has a binary of its own when it needs a newer build than the writer and the loaders
# (since 2026-12-12: a master build, for FORMAT Chart on the site). Without it, the shared one.
if [[ -z "${READER_BINARY:-}" && -x /usr/local/bin/clickhouse-reader ]]; then
    READER_BINARY=/usr/local/bin/clickhouse-reader
fi
BINARY="${READER_BINARY:-/usr/local/bin/clickhouse}"
HTTP_PORT="$(sed -nE 's/^http_port:[[:space:]]*([0-9]+).*/\1/p' "$CONFIG" | head -1)"
: "${HTTP_PORT:=8223}"
WAIT="${READER_WAIT:-900}"

listening() { ss -ltn 2>/dev/null | grep -q ":$HTTP_PORT[[:space:]]"; }
server_pids() { ps -eo pid,args | awk -v c="$CONFIG" '$0 ~ c && !/awk/ {print $1}'; }

case "${1:-}" in
    --status)
        if listening; then echo "reader: up on :$HTTP_PORT"; exit 0
        else echo "reader: not listening on :$HTTP_PORT"; exit 1; fi ;;
    --restart)
        for p in $(server_pids); do kill "$p" 2>/dev/null || true; done
        for _ in $(seq 60); do listening || break; sleep 1; done ;;
    "") if listening; then echo "reader: already up on :$HTTP_PORT"; exit 0; fi ;;
    *)  sed -n '2,8p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac

[ -f "$CONFIG" ] || { echo "reader: no config at $CONFIG" >&2; exit 1; }
[ -x "$BINARY" ] || { echo "reader: no ClickHouse binary at $BINARY" >&2; exit 1; }

cd "$(dirname "$CONFIG")"
mkdir -p logs
setsid nohup "$BINARY" server --config-file="$CONFIG" >> logs/stdout.log 2>&1 < /dev/null &
echo "reader: starting, attaching the published database"

# It attaches every published table from object storage before it listens, which takes minutes.
for _ in $(seq "$WAIT"); do
    listening && { echo "reader: up on :$HTTP_PORT"; exit 0; }
    sleep 1
done
echo "reader: did not start within ${WAIT}s; see $(dirname "$CONFIG")/logs/error.log" >&2
exit 1
