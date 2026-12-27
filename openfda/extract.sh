#!/usr/bin/env bash
# extract.sh <endpoint> <file.zip> <records> <output directory>
# One file of openFDA to one Native file per table, <output>/<file>.<table>.native.zst. The last thing it
# writes is <file>.ok, with a hash of everything the output depends on: a file that has it is not done again.
# Runs in parallel, one process per file, and touches nothing but its own output.
set -euo pipefail
endpoint="$1" zip="$2" records="$3" out="$4"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/tables.sh"
base="$out/$(basename "$zip" .json.zip)"
read -ra tables <<<"${OPENFDA_TABLES[$endpoint]}"
version="$(cat "$zip.etag" "$here"/{extract.sh,convert.py,functions.sql,flatten.py} "$here"/extract/* $(printf "$here/%s.sql " "${tables[@]}") | sha256sum | cut -c1-32) $records"
[ "$(cat "$base.ok" 2>/dev/null)" != "$version" ] || exit 0
rm -f "$base".*

tmp="$(mktemp -d "$out/tmp-XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
convert() { python3 -I "$here/convert.py" "$@"; }

# Header lines up to `"results": [`, then the records, then `  ]` and `}`. What is left is a JSON array.
records_of() { echo '['; unzip -p "$zip" | sed -e '1,/^  "results": \[$/d' -e '$d'; }

{
    cat "$here/functions.sql"
    # The tables to fill, exactly as they are defined, but in memory.
    for t in "${tables[@]}"; do
        sed -E -e "s/^ATTACH TABLE datasets\.openfda_([a-z0-9_]+) UUID '[^']+'/CREATE TABLE out_\1/" \
               -e 's/^ENGINE = MergeTree/ENGINE = Memory;/' -e '/^ORDER BY /d' -e '/^SETTINGS disk/d' \
               -e '/^    INDEX /d' "$here/$t.sql" \
            | python3 -I -c 'import re, sys; print(re.sub(r",\n\)\nENGINE", "\n)\nENGINE", sys.stdin.read()))'
    done
    echo "CREATE TABLE r ENGINE = Memory AS SELECT * FROM table;"
    echo "SELECT throwIf(count() != $records, 'not the number of records in the manifest') FROM r FORMAT Null;"
} > "$tmp/query.sql"

structure="" format=JSONEachRow
case "$endpoint" in
    drug/event | research/covidmirnaandproteomics)
        structure="$(cat "$here/extract/${endpoint/\//_}.structure")"
        cat "$here/extract/${endpoint/\//_}.sql" >> "$tmp/query.sql" ;;
    device/event)
        structure="$(convert structure "$here/openfda_device_events.sql"),
            device Array(Tuple($(convert structure "$here/openfda_device_event_devices.sql" e mdr_report_key))),
            patient Array(Tuple($(convert structure "$here/openfda_device_event_patients.sql" e mdr_report_key))),
            mdr_text Array(Tuple($(convert structure "$here/openfda_device_event_texts.sql" e mdr_report_key)))"
        cat "$here/extract/device_event.sql" >> "$tmp/query.sql" ;;
    drug/label)
        structure="json String" format=JSONAsString
        cat "$here/extract/drug_label.sql" >> "$tmp/query.sql" ;;
    research/tobacco*)
        # The count is of values, not of records, for these.
        structure="study String, record UInt32, field String, value String"
        sed -i -e "s/count() != $records/uniqExact(record) != $records/" "$tmp/query.sql"
        echo "INSERT INTO out_tobacco_research SELECT * FROM r;" >> "$tmp/query.sql"
        records_of() { unzip -p "$zip" | python3 -I "$here/flatten.py" "${endpoint#*/}"; } ;;
    *)
        structure="$(convert structure "$here/${tables[0]}.sql")"
        echo "INSERT INTO out_${tables[0]#openfda_} SELECT {${tables[0]}} FROM r;" >> "$tmp/query.sql" ;;
esac
for t in "${tables[@]}"; do
    echo "SELECT * FROM out_${t#openfda_} INTO OUTFILE '$tmp/$t.native.zst' FORMAT Native;" >> "$tmp/query.sql"
    args=()
    case "$t" in
        openfda_device_event_*) args=(e mdr_report_key) ;;
        openfda_drug_labels) args=(e) ;;
    esac
    # {<table>}: the conversions; {structure:<table>}: the raw structure
    if grep -q "{$t}\|{structure:$t}" "$tmp/query.sql"; then
        convert select "$here/$t.sql" "${args[@]}" > "$tmp/select"
        convert structure "$here/$t.sql" > "$tmp/structure"
        python3 -I - "$tmp" "$t" <<'PY'
import sys
d, t = sys.argv[1:]
q = open(f"{d}/query.sql").read()
q = q.replace("{" + t + "}", open(f"{d}/select").read()).replace("{structure:" + t + "}", open(f"{d}/structure").read().strip())
open(f"{d}/query.sql", "w").write(q)
PY
    fi
done

# Every unknown field is an error, at the top level and inside: FDA adds some now and then, and a new one
# has to be added to the table, not lost.
records_of | clickhouse local --path "$tmp/db" --max_threads "${OPENFDA_THREADS:-4}" \
    --input-format "$format" --structure "$structure" \
    --input_format_skip_unknown_fields 0 --input_format_json_ignore_unknown_keys_in_named_tuple 0 \
    --max_insert_threads 1 --queries-file "$tmp/query.sql" || { echo "$zip: could not be converted" >&2; exit 1; }
for t in "${tables[@]}"; do mv "$tmp/$t.native.zst" "$base.$t.native.zst"; done
echo "$version" > "$base.ok"
