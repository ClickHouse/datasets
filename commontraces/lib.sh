# Shared by populate and update: brings the tables to the state of the site's index.
#
# TRACES GET TAKEN DOWN, usually because something private was in them, and the site asks whoever
# keeps a copy to follow. So every run deletes what the index no longer has, and nothing is mirrored
# to raw/.
#
# The row in `commontraces` is written last and deleted first. A trace with messages or images but no
# row is therefore what an interrupted run left, and the next one deletes it and loads it again.
#
# Rows are deleted with ALTER TABLE ... DELETE, never by replacing the table: the readers' refresh only
# adds parts, and a mutated part covers the one it came from, while a replaced one would stay.
CT_INDEX="https://files.commontraces.org/exports/index.jsonl.gz"

# ct_delete <table> <column> <file with ids>
ct_delete() {
    local table="$1" column="$2" ids="$3" list
    [ -s "$ids" ] || return 0
    ! grep -qvE '^[0-9a-z]+$' "$ids" || die "unexpected ids in $ids"
    list="'$(paste -sd, "$ids" | sed "s/,/','/g")'"
    log "$table: deleting the rows of $(wc -l < "$ids") traces"
    ch --max_query_size 10000000 --query "ALTER TABLE \`$DB\`.\`$table\` DELETE WHERE $column IN ($list)
        SETTINGS mutations_sync = 2" || die "$table: the delete failed; see system.mutations"
}

ct_run() {
    local w="$WORK_DIR" incomplete=0 want have
    mkdir -p "$w/files"
    curl -fsSL --retry 5 --retry-all-errors --max-time 300 -o "$w/index.jsonl.gz" "$CT_INDEX" || die "could not fetch the index"
    gunzip -cf "$w/index.jsonl.gz" > "$w/index.jsonl" || die "the index is not a complete gzip file"
    ch --output_format_json_quote_64bit_integers 0 --output_format_json_named_tuples_as_objects 1 --query "
        SELECT id, kind, title, notes, outcome, harness, model, file, steps, pictures, bytes,
               toUnixTimestamp(published) AS published, feedback
        FROM \`$DB\`.commontraces FORMAT JSONEachRow" > "$w/have.jsonl"
    want="$(wc -l < "$w/index.jsonl")"; have="$(wc -l < "$w/have.jsonl")"
    # One contributor can take back thousands of traces. Half of everything is a broken index.
    [ "${COMMONTRACES_FORCE:-0}" = 1 ] || { [ "$want" -ge 5000 ] && [ $((want * 2)) -ge "$have" ]; } \
        || die "only $want traces in the index, $have loaded; COMMONTRACES_FORCE=1 to follow it anyway"
    python3 -I "$DATASET_DIR/plan.py" "$w/index.jsonl" "$w/have.jsonl" "$w" || die "plan.py failed"

    ct_delete commontraces id "$w/drop_rows.txt"
    ch_query "SELECT DISTINCT trace_id FROM (
            SELECT trace_id FROM \`$DB\`.commontraces_messages UNION ALL SELECT trace_id FROM \`$DB\`.commontraces_images)
        WHERE trace_id NOT IN (SELECT id FROM \`$DB\`.commontraces)" > "$w/orphans.txt"
    # A row dropped only for its new metadata has its messages in place, and they stay.
    python3 -I - "$w" <<'PY' > "$w/drop.txt"
import json, sys
w = sys.argv[1]
read = lambda name: set(open(f"{w}/{name}", encoding="utf-8").read().split())
rows = {json.loads(line)["id"] for line in open(f"{w}/rows.jsonl", encoding="utf-8")}
fetch = {json.loads(line)["id"] for line in open(f"{w}/fetch.jsonl", encoding="utf-8")}
print("\n".join(sorted(read("drop_traces.txt") | read("orphans.txt") - (rows - fetch))))
PY
    sed -i '/^$/d' "$w/drop.txt"
    ct_delete commontraces_messages trace_id "$w/drop.txt"
    ct_delete commontraces_images trace_id "$w/drop.txt"

    # Load what could be fetched, and fail at the end if that was not everything.
    python3 -I "$DATASET_DIR/fetch.py" "$w/fetch.jsonl" "$w/files" || incomplete=1
    python3 -I "$DATASET_DIR/convert.py" "$w/fetch.jsonl" "$w/files" "$w/messages.jsonl" "$w/images.jsonl" "$w/loaded.txt" \
        || die "convert.py failed"
    ch_insert_file commontraces_messages "$w/messages.jsonl" JSONEachRow --input_format_skip_unknown_fields 0
    if [ -s "$w/images.jsonl" ]; then
        ch --query "INSERT INTO \`$DB\`.commontraces_images
            SELECT trace_id, step, number, type, length(image) AS bytes, base64Decode(data) AS image
            FROM input('trace_id String, step UInt32, number UInt16, type String, data String') FORMAT JSONEachRow" \
            < "$w/images.jsonl"
    fi
    # Rows of traces that were not fetched wait for the next run.
    python3 -I - "$w" <<'PY' > "$w/insert.jsonl"
import json, sys
w = sys.argv[1]
loaded = set(open(f"{w}/loaded.txt").read().split())
missing = {json.loads(line)["id"] for line in open(f"{w}/fetch.jsonl", encoding="utf-8")} - loaded
sys.stdout.reconfigure(encoding="utf-8")
sys.stdout.writelines(line for line in open(f"{w}/rows.jsonl", encoding="utf-8") if json.loads(line)["id"] not in missing)
PY
    ch_insert_file commontraces "$w/insert.jsonl" JSONEachRow --input_format_skip_unknown_fields 0

    log "loaded: $(table_rows commontraces) traces, $(table_rows commontraces_messages) messages, $(table_rows commontraces_images) images"
    [ "$incomplete" = 0 ] || die "some traces could not be fetched; the next run tries again"
    rm -rf "${w:?}"/*
}
