#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# Loads hits_v1, visits_v1 and hits_100m_obfuscated_v1 from datasets.clickhouse.com (server-side).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse python3
create_tables

# metrica_cols <table> <what> - the read structure, or the SELECT list, for one table.
#
# THE TABLE HAS 128 COLUMNS AND THE FILE HAS 133, and both numbers are right. hits_v1 carries
# `ParsedParams Nested(Key1 String, ..., ValueDouble Float64)`. The file serialises that as six
# tab-separated array fields; the table holds it as ONE column - this schema was ATTACHed, so
# the Nested was taken literally rather than flattened into six arrays, and it is stored as
# Array(Tuple(...)). Passing the table's own structure to url() therefore read 133 columns and
# tried to put them into 128:
#
#   Code: 20. Number of columns doesn't match (source: 133 and result: 128)
#
# and naming the targets `ParsedParams.Key1` does not work either, because with an unflattened
# Nested there is no such column to name:
#
#   Code: 16. No such column ParsedParams.Key1 in table datasets.metrica_hits_staging
#
# So the file is read as its 133 flat fields and the six are zipped back into one value:
# `structure` declares `ParsedParams.Key1 Array(String)` and the rest, and `select` emits
# arrayZip(...) in that column's place, giving 128 columns to match the table.
metrica_cols() {
    ch_query "SELECT name, type FROM system.columns
              WHERE database = '$DB' AND table = '$1' AND default_kind = ''
              ORDER BY position FORMAT TSV" \
    | python3 -c '
import re, sys
what = sys.argv[1]
out = []
for line in sys.stdin:
    line = line.rstrip("\n")
    if not line:
        continue
    name, type_ = line.split("\t", 1)
    m = re.match(r"^Nested\((.*)\)$", type_)
    if not m:
        out.append("`%s` %s" % (name, type_) if what == "structure" else "`%s`" % name)
        continue
    # Split the Nested body on its own top-level commas, not on a comma inside
    # a parameterised type such as Decimal(9, 2).
    depth, field, fields = 0, "", []
    for ch in m.group(1):
        if ch == "(": depth += 1
        elif ch == ")": depth -= 1
        if ch == "," and depth == 0:
            fields.append(field); field = ""
        else:
            field += ch
    fields.append(field)
    subs = [f.strip().split(None, 1) for f in fields]
    if what == "structure":
        out += ["`%s.%s` Array(%s)" % (name, n, t) for n, t in subs]
    else:
        out.append("arrayZip(%s)" % ", ".join("`%s.%s`" % (name, n) for n, _ in subs))
print(", ".join(out))
' "$2"
}

metrica_load() {   # <table> <url>
    local t="$1" u="$2" sel structure
    sel="$(metrica_cols "$t" select)"
    structure="$(metrica_cols "$t" structure)"
    full_load "$t" "SELECT $sel FROM url('$u', 'TSV', '$structure')" --max_insert_block_size 100000
    log "$t: $(table_rows "$t") rows"
}

metrica_load metrica_hits       "https://datasets.clickhouse.com/hits/tsv/hits_v1.tsv.xz"
metrica_load metrica_visits     "https://datasets.clickhouse.com/visits/tsv/visits_v1.tsv.xz"
metrica_load metrica_hits_100m  "https://datasets.clickhouse.com/hits/tsv/hits_100m_obfuscated_v1.tsv.xz"
