#!/usr/bin/env bash
# runner: inline
# timeout: 30m
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

D="\`$DB\`"
assert_min_rows commontraces 5000
assert_unique commontraces id
assert_unique commontraces_messages "trace_id, step"
assert_unique commontraces_images "trace_id, step, number"
assert_query "a trace was published in the last three days" "SELECT max(published) > now() - INTERVAL 3 DAY FROM $D.commontraces"

# Takedowns: nothing may stay without a row, and the rows must be the site's. The index is cached for four
# hours and the update runs every six, so a few of the traces may be newer or older than ours.
assert_query "no messages or images of a trace that is not in the table" "
    SELECT (SELECT count() FROM $D.commontraces_messages WHERE trace_id NOT IN (SELECT id FROM $D.commontraces))
         + (SELECT count() FROM $D.commontraces_images WHERE trace_id NOT IN (SELECT id FROM $D.commontraces)) = 0"
index="$WORK_DIR/index.jsonl"
if curl -fsSL --retry 5 --retry-all-errors --max-time 300 https://files.commontraces.org/exports/index.jsonl.gz | gunzip > "$index"; then
    last="$(date -u -d '-26 hours' +%s)"
    ch_query "SELECT id FROM $D.commontraces ORDER BY id" > "$WORK_DIR/ours"
    # shellcheck disable=SC2016
    missing="$(python3 -I -c '
import json, sys
ours = set(open(sys.argv[2]).read().split())
site = [json.loads(line) for line in open(sys.argv[1], encoding="utf-8")]
print(sum(r["id"] not in ours and r["published"] < int(sys.argv[3]) for r in site), len(ours - {r["id"] for r in site}))
' "$index" "$WORK_DIR/ours" "$last")"
    if [ "${missing%% *}" = 0 ]; then monitor_ok "every trace published over 26 hours ago is loaded"
    else monitor_fail "${missing%% *} traces of the index, published over 26 hours ago, are not loaded"; fi
    # Some are always taken down between two updates; many means that the deletes do not happen.
    if [ "${missing##* }" -le 500 ]; then monitor_ok "${missing##* } loaded traces are gone from the index"
    else monitor_fail "${missing##* } loaded traces are gone from the index"; fi
else
    monitor_fail "could not fetch the index"
fi
rm -f "$index" "$WORK_DIR/ours"

assert_query "every trace has as many messages and images as the index says" "
    SELECT count() = 0 FROM $D.commontraces AS t
    LEFT JOIN (SELECT trace_id, count() AS n, sum(images) AS i, max(step) AS last FROM $D.commontraces_messages GROUP BY trace_id) AS m ON m.trace_id = t.id
    LEFT JOIN (SELECT trace_id, count() AS n FROM $D.commontraces_images GROUP BY trace_id) AS p ON p.trace_id = t.id
    WHERE t.kind = 'trace' AND (m.n != t.steps OR m.last != t.steps OR m.i != t.pictures OR p.n != t.pictures)"
assert_query "the roles are the four known ones" "
    SELECT countIf(role NOT IN ('user', 'assistant', 'tool', 'system')) = 0 FROM $D.commontraces_messages
    WHERE trace_id NOT IN (SELECT id FROM $D.commontraces WHERE kind != 'trace')"
assert_query "over 95% of the tool results have the name of their tool" "
    SELECT countIf(tool_name != '') / count() > 0.95 FROM $D.commontraces_messages WHERE role = 'tool'"
assert_query "the images are images of the type they say" "
    SELECT countIf(NOT multiIf(
        type = 'image/png', startsWith(image, unhex('89504E470D0A1A0A')),
        type = 'image/jpeg', startsWith(image, unhex('FFD8FF')),
        type = 'image/webp', startsWith(image, 'RIFF'),
        type = 'image/gif', startsWith(image, 'GIF8'), 0)) <= 0.001 * count()
    FROM $D.commontraces_images"
monitor_finish
