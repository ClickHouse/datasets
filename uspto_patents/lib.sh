# USPTO patents: PatentsView's bibliographic, disambiguated and full-text tables for every US patent
# granted since 1976 and every pre-grant publication since 2001, plus the USPTO Patent Assignment
# Dataset. All of it from the USPTO Open Data Portal (data.uspto.gov), the only place it is still
# published.
#
# Licenses: the PatentsView tables are CC BY 4.0 (PatentsView, USPTO Office of the Chief
# Economist); the Patent Assignment Dataset is a US Government work in the public domain. See the
# README for the wording and where it is stated.
#
# An API key is required. PatentsView moved its bulk tables to the Open Data Portal in 2025, and the
# old direct links (https://s3.amazonaws.com/data.patentsview.org/download/g_patent.tsv.zip and
# friends) now answer 403 AccessDenied. The portal serves them through its Bulk Datasets API,
#
#   GET https://api.uspto.gov/api/v1/datasets/products/<product>?includeFiles=true
#   GET https://api.uspto.gov/api/v1/datasets/products/files/<product>/<file name>
#
# and every request without an `X-API-KEY` header answers 401 Unauthorized (verified 2026-11-28,
# for both). The key is free but personal: a USPTO.gov account verified through ID.me, then
# https://data.uspto.gov/myodp. Set USPTO_API_KEY in config.env.
#
# Five products, every file of each:
#
#   PVGPATDIS    granted patents, ~35 tables, one file each              g_*.tsv.zip     ~19 GB zipped
#   PVPGPUBDIS   pre-grant publications, ~25 tables                       pg_*.tsv.zip
#   PVGPATTXT    granted long text: claims, brief summary, detailed       g_<t>_<year>    ~120 GB
#                description, drawing descriptions, one file per year
#   PVPGPUBTXT   the same for pre-grant publications, 2001 onwards        pg_<t>_<year>   ~95 GB
#   ECORSEXC     Patent Assignment Dataset: one csv.zip of six tables                     ~1.2 GB
#
# One table per PatentsView file name, uspto_patents_<name without .tsv.zip and the year>. The
# yearly files of a long-text table all go into one table and carry `file_year`.
#
# The files are quoted TSV. Every string field is in double quotes, CSV-style, with a doubled quote
# for a literal one and real newlines inside the quotes (claims and descriptions are multi-line);
# numbers are bare. TabSeparated would keep the quotes and split records at every newline. The
# read that is correct is CustomSeparated with a tab delimiter and CSV escaping - the same
# combination sec_financials needed for the SEC's files. Backslashes are literal.
#
# Every file is read by position with every column as a String, after its header has been checked
# against the column list in the table's own .sql. CustomSeparatedWithNames with
# input_format_with_names_use_header = 0 skips the header row without matching anything by name, so a
# renamed column fails the header check instead of loading as empty strings.
#
# The source re-issues every file each quarter: PatentsView rebuilds the whole database for each
# release (the disambiguation is redone from scratch), and the portal shows a new modified time on
# every file. So the unit of work is a table, and a table is rebuilt whole in a staging table and
# swapped in when any of its files has changed. A table of yearly files is built file by file -
# each file into a staging table of its own, checked, then moved into the table's release
# staging - so an interrupted build resumes at the file it was on.
#
# Counts are checked against the source, not against the parser. A quoted record can span many
# lines, so `wc -l` is no count; uspto_count_records counts the newlines that fall outside quotes,
# by quote parity, with tr and python - code that shares nothing with ClickHouse's parser. A file
# whose staged rows differ from that count is refused.

USPTO_API="${USPTO_API:-https://api.uspto.gov/api/v1/datasets}"
USPTO_PRODUCTS="${USPTO_PRODUCTS:-PVGPATDIS PVPGPUBDIS PVGPATTXT PVPGPUBTXT ECORSEXC}"
# Tables built at once. Each holds one download and one insert; the long-text tables are wide rows
# of tens of kilobytes, and the writer's memory is shared with every other load (see README).
USPTO_JOBS="${USPTO_JOBS:-1}"
# A table-name regex, for smoke tests only: USPTO_ONLY='^uspto_patents_g_patent$'.
USPTO_ONLY="${USPTO_ONLY:-}"
USPTO_UA="${USPTO_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
# The fewest data files each product has had. A listing that comes back short is a listing that
# failed, not a source that shrank - it must stop the run rather than drop the missing tables.
declare -A USPTO_MIN_FILES=([PVGPATDIS]=30 [PVPGPUBDIS]=20 [PVGPATTXT]=190 [PVPGPUBTXT]=90 [ECORSEXC]=1)

# The file arrives on stdin and is read as clickhouse-local's implicit `table`, with --input-format and
# --structure. Not as file('/dev/stdin', ...), which looks equivalent and is not: given an
# --input-format, clickhouse-local also opens stdin for `table`, the two readers take blocks from the
# same pipe, and rows vanish without an error - 640,936 of g_claims_1976's 666,013 came through.
# Without --input-format it instead sniffs stdin to guess one, and on the long-text files fails with
# CANNOT_DETECT_FORMAT. One reader, named once, is the only form that is right.
USPTO_PV_FMT=(--format_custom_field_delimiter=$'\t' --format_custom_escaping_rule=CSV
              --format_custom_row_before_delimiter= --format_custom_row_after_delimiter=$'\n'
              --format_custom_row_between_delimiter= --input_format_with_names_use_header=0
              --input-format=CustomSeparatedWithNames)

# The Patent Assignment Dataset's files, by the name inside csv.zip, and the table each goes to.
declare -A USPTO_ASSIGNMENT_TABLES=(
    [assignment.csv]=uspto_patents_assignment
    [assignee.csv]=uspto_patents_assignment_assignee
    [assignor.csv]=uspto_patents_assignment_assignor
    [documentid.csv]=uspto_patents_assignment_documentid
    [documentid_admin.csv]=uspto_patents_assignment_documentid_admin
    [assignment_conveyance.csv]=uspto_patents_assignment_conveyance
)

uspto_blocked_marker() { echo "$STATE_DIR/blocked"; }

uspto_require_key() {
    [ -n "${USPTO_API_KEY:-}" ] || die "USPTO_API_KEY is not set. The Open Data Portal answers 401 to every
  bulk-data request without one. Get a key at https://data.uspto.gov/myodp (USPTO.gov account,
  verified through ID.me) and put USPTO_API_KEY=... in config.env."
}

# uspto_get <url> <dest> -> 0 ok; dies (with the marker raised) when the portal refuses us.
#
# 401 and 403 are the key being wrong or revoked and 429 is the rate limit; none of them get better
# by asking again for the next file, so all three stop the run instead of turning every remaining
# table into a warning. Anything else is retried, resuming the partial file.
uspto_get() {
    local url="$1" dest="$2" code attempt
    [ ! -e "$(uspto_blocked_marker)" ] || die "the portal refused an earlier request ($(cat "$(uspto_blocked_marker)")); remove $(uspto_blocked_marker) to try again"
    for attempt in 1 2 3 4 5; do
        code="$(curl -sS -L --http1.1 -C - --max-time 21600 --connect-timeout 60 -A "$USPTO_UA" \
                    -H "X-API-KEY: $USPTO_API_KEY" -o "$dest" -w '%{http_code}' "$url" 2>>"$WORK_DIR/curl.err")" || true
        case "$code" in
            200|206) return 0 ;;
            416) return 0 ;;    # resumed a file that was already complete
            401|403|429)
                printf '%s %s %s\n' "$(date -u +%FT%TZ)" "$code" "$url" > "$(uspto_blocked_marker)"
                die "the portal answered $code for $url; stopping (marker: $(uspto_blocked_marker))" ;;
        esac
        warn "$url: HTTP ${code:-none} on attempt $attempt"
        sleep $((attempt * 30))
    done
    return 1
}

# uspto_catalogue <out> - writes TSV: product, file name, bytes, modified, download URL - every data
# file of every product, sorted. Dies on an empty or short listing.
uspto_catalogue() {
    uspto_require_key
    local out="$1" p json n
    : > "$out.tmp"
    for p in $USPTO_PRODUCTS; do
        json="$WORK_DIR/product-$p.json"
        rm -f "$json.tmp"
        uspto_get "$USPTO_API/products/$p?includeFiles=true" "$json.tmp" || die "$p: could not read the product listing"
        mv "$json.tmp" "$json"
        python3 -I - "$p" "$json" "$USPTO_API" > "$WORK_DIR/product-$p.tsv" <<'PY' || die "$p: could not parse the product listing"
import json, sys
product, path, api = sys.argv[1], sys.argv[2], sys.argv[3]
doc = json.load(open(path))
# Every object that describes a file, wherever the response nests it (bulkDataProductBag ->
# productFileBag -> fileDataBag at the time of writing). The declared count is checked so that a
# paginated or truncated answer cannot pass for a complete one.
files, declared = [], []
def walk(x):
    if isinstance(x, dict):
        if 'fileName' in x:
            files.append(x)
        if 'fileDataBag' in x and isinstance(x.get('count'), int):
            declared.append(x['count'])
        for v in x.values():
            walk(v)
    elif isinstance(x, list):
        for v in x:
            walk(v)
walk(doc)
if declared and sum(declared) != len(files):
    sys.exit('%s: the listing declares %d files and contains %d' % (product, sum(declared), len(files)))
for f in files:
    name = f['fileName']
    if product == 'ECORSEXC':
        if not name.lower().endswith('csv.zip'):
            continue
    elif not name.endswith('.tsv.zip'):
        continue
    url = f.get('fileDownloadURI') or '%s/products/files/%s/%s' % (api, product, name)
    modified = f.get('fileLastModifiedDateTime') or f.get('fileReleaseDate') or f.get('fileDate') or ''
    print('\t'.join([product, name, str(f.get('fileSize') or 0), str(modified), url]))
PY
        n="$(grep -c . "$WORK_DIR/product-$p.tsv" || true)"
        [ "${n:-0}" -ge "${USPTO_MIN_FILES[$p]:-1}" ] \
            || die "$p lists ${n:-0} data files; at least ${USPTO_MIN_FILES[$p]:-1} expected - refusing to treat a short listing as the source"
        log "$p: $n data files"
        cat "$WORK_DIR/product-$p.tsv" >> "$out.tmp"
        sleep 1
    done
    sort -t$'\t' -k1,2 "$out.tmp" > "$out"
    rm -f "$out.tmp"
}

# uspto_file_table <file name> -> "<table>\t<year>" (year 0 for a one-file table)
uspto_file_table() {
    local stem="${1%.tsv.zip}"
    if [[ "$stem" =~ ^(.*)_([0-9]{4})$ ]]; then
        printf 'uspto_patents_%s\t%s\n' "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}"
    else
        printf 'uspto_patents_%s\t0\n' "$stem"
    fi
}

# uspto_columns <table> -> "name<TAB>type" per column, in order, from the table's .sql
uspto_columns() {
    python3 -I - "$DATASET_DIR/$1.sql" <<'PY'
import re, sys
text = open(sys.argv[1]).read()
body = text[text.index('\n(\n') + 3:text.index('\n)\nENGINE')]
for line in body.split('\n'):
    m = re.match(r"^    (\w+) (.+?)(?: COMMENT '(?:[^']|'')*')?,?$", line)
    if not m:
        sys.exit('cannot parse column line: ' + line)
    print(m.group(1) + '\t' + m.group(2))
PY
}

# uspto_source_columns <table> - the columns the source file carries, comma-separated, in order:
# every column except the ones the loader derives.
uspto_source_columns() {
    case "$1" in
        uspto_patents_g_persistent_*|uspto_patents_pg_persistent_*) die "$1 has a per-release header; see uspto_select_persistent" ;;
    esac
    uspto_columns "$1" | cut -f1 | grep -vx 'file_year' | paste -sd, -
}

# A source is "<zip>#<member>": files are streamed out of the zip with `unzip -p` and never written
# unpacked. A year of pre-grant descriptions is ~20 GB of TSV, and this machine's root volume is
# shared with every other load - writing that out and reading it back costs more than unpacking it
# twice. A plain path (no #) is read as it is, for tests.
uspto_cat() {
    case "$1" in
        *'#'*) unzip -p "${1%%#*}" "${1#*#}" ;;
        *) cat "$1" ;;
    esac
}

# uspto_header <source> - the first line, unquoted, comma-joined. Headers never contain newlines.
# Python rather than `unzip -p | head -1`: head exits after one line, unzip dies of SIGPIPE, and
# under pipefail that is a failed command substitution.
uspto_header() {
    python3 -I -c '
import sys, zipfile
src = sys.argv[1]
if "#" in src:
    z, m = src.split("#", 1)
    line = zipfile.ZipFile(z).open(m).readline()
else:
    line = open(src, "rb").readline()
line = line.decode("utf-8", "replace")
for a, b in (("\r", ""), ("\n", ""), ("\"", ""), ("\t", ",")):
    line = line.replace(a, b)
sys.stdout.write(line)
' "$1"
}

# uspto_check_header <table> <file> - dies unless the header is the .sql's source columns, in order
uspto_check_header() {
    local want got
    want="$(uspto_source_columns "$1")"
    got="$(uspto_header "$2")"
    [ "$got" = "$want" ] || die "$(basename "$2"): header does not match $1.sql
  expected: $want
  found:    $got"
}

# uspto_select <table> <year> [PV|CSV] - the SELECT that reads one source file into the table. It
# reads clickhouse-local's stdin table, whose --structure is uspto_structure of the source columns.
#
# Each column is read as a String and converted according to the type in the .sql:
#   String                      as is
#   UInt32 (sequences)          toUInt32, which fails the load on anything that is not a number
#   Nullable(UIntN)             NULL when empty; anything else that is not a number fails the load
#   Nullable(Float64)           the same
#   Nullable(Bool)              0/1, TRUE/FALSE in any case; the source uses both spellings
#   Nullable(Date32)            NULL when empty or impossible. The source has filing dates such as
#                               1074-08-14 and 2013-00-00, typed in that way and published as they
#                               were typed. They cannot be Date32 (1900-2299), and toDate32OrNull would
#                               not refuse them - it saturates to 1900-01-01, which reads as data. So
#                               the year is checked first and anything outside 1900-2299 is NULL; a
#                               value that is not shaped like a date at all fails the load.
# The failures are throwIf()s in the WHERE clause, so a column that shifted fails the file with the
# column's name rather than quietly becoming NULLs.
uspto_select() {
    local t="$1" year="$2" fmt="${3:-PV}"
    local cols
    cols="$(uspto_columns "$t")" || die "$t: could not read its columns"
    python3 -I - "$t" "$year" "$fmt" "$cols" <<'PY'
import sys
t, year, fmt, spec = sys.argv[1:5]
cols = [l.split('\t') for l in spec.split('\n') if l.strip()]
src = [c for c in cols if c[0] != 'file_year']
exprs, checks = [], []
for i, (name, typ) in enumerate(src, 1):
    c = 'c%d' % i
    base = typ.replace('Nullable(', '').replace('LowCardinality(', '').rstrip(')')
    nullable = typ.startswith('Nullable(')
    if base == 'String':
        e = c
    elif base == 'Date32':
        e = "if(match(%s, '^(19|2[0-2])[0-9][0-9]-[0-9][0-9]-[0-9][0-9]$'), toDate32OrNull(%s), NULL)" % (c, c)
        checks.append(("%s != '' AND NOT match(%s, '^[0-9]{4}-[0-9]{2}-[0-9]{2}$')" % (c, c), name + ' is not a date'))
    elif base == 'Bool':
        e = "multiIf(lower(%s) IN ('1', 'true'), true, lower(%s) IN ('0', 'false'), false, NULL)" % (c, c)
        checks.append(("%s != '' AND lower(%s) NOT IN ('0', '1', 'true', 'false')" % (c, c), name + ' is not a flag'))
    elif base in ('UInt8', 'UInt16', 'UInt32', 'UInt64'):
        # Through UInt64, because a narrower OrNull conversion wraps a value too big for the type
        # instead of refusing it; the range is checked here, explicitly.
        top = {'UInt8': 255, 'UInt16': 65535, 'UInt32': 4294967295, 'UInt64': 18446744073709551615}[base]
        v = 'toUInt64OrNull(%s)' % c
        bad = '(%s IS NULL OR %s > %d)' % (v, v, top)
        if nullable:
            e = "if(%s = '', NULL, to%s(%s))" % (c, base, v)
            checks.append(("%s != '' AND %s" % (c, bad), name + ' is not a ' + base))
        else:
            e = 'to%s(ifNull(%s, 0))' % (base, v)
            checks.append((bad, name + ' is not a ' + base))
    elif base == 'Float64':
        e = "if(%s = '', NULL, toFloat64OrNull(%s))" % (c, c)
        checks.append(("%s != '' AND toFloat64OrNull(%s) IS NULL" % (c, c), name + ' is not a number'))
    else:
        sys.exit('%s: no conversion for type %s' % (name, typ))
    exprs.append('    %s AS `%s`' % (e, name))
if len(src) != len(cols):
    exprs.append('    toUInt16(%s) AS file_year' % int(year))
print('SELECT')
print(',\n'.join(exprs))
print('FROM table')
if checks:
    print('WHERE ' + '\n  + '.join("throwIf(%s, '%s: %s')" % (cond, t, msg) for cond, msg in checks) + ' = 0')
PY
}

# uspto_structure <n> - the stdin table's structure: n String columns c1..cn
uspto_structure() {
    seq 1 "$1" | sed 's/.*/c& String/' | paste -sd, - | sed 's/,/, /g'
}

# uspto_count_records <source> - records in a quoted TSV or CSV file, header excluded.
#
# A record ends at a newline outside double quotes. A doubled quote inside a field is two quotes and
# leaves the parity alone, so the parity of the quotes seen so far is all that is needed. tr keeps
# only quotes and newlines (300 MB of claims become a few MB) and python counts the boundaries. None
# of it is ClickHouse's parser, which is the point: the two counts are independent.
uspto_count_records() {
    uspto_cat "$1" | tr -cd '"\n' | python3 -I -c '
import sys
inq = 0
n = 0
while True:
    chunk = sys.stdin.buffer.read(1 << 24)
    if not chunk:
        break
    parts = chunk.split(b"\n")
    for i, p in enumerate(parts):
        inq ^= p.count(b"\"") & 1
        if i < len(parts) - 1 and not inq:
            n += 1
if inq:
    sys.exit("unbalanced quotes at the end of the file")
print(n - 1)
'
}

# ---- the persistent-id tables -------------------------------------------------------------------
#
# g_persistent_assignee and its three siblings have one column per PatentsView release -
# disamb_assignee_id_20181127, ..._20190312 and so on - and every release adds one. A fixed column
# list would break each quarter, so these are unpivoted: one row per (document, sequence, release)
# that has an id, the release date taken from the column name. The header is still checked: the
# first two names exactly, the rest by pattern and in ascending date order.

# uspto_persistent_dates <table> <file> -> the release dates (YYYYMMDD) of the file's columns, one
# per line; fails if the header is not that shape.
uspto_persistent_dates() {
    local t="$1" f="$2" key="" seq="" kind=""
    case "$t" in
        uspto_patents_g_*)  key=patent_id ;;
        uspto_patents_pg_*) key=pgpub_id ;;
    esac
    case "$t" in
        *_assignee) seq=assignee_sequence; kind=assignee ;;
        *_inventor) seq=inventor_sequence; kind=inventor ;;
    esac
    python3 -I -c '
import re, sys
key, seq, kind, name, header = sys.argv[1:6]
h = header.strip().split(",")
if h[:2] != [key, seq]:
    sys.exit("%s: header starts %s, expected %s,%s" % (name, h[:2], key, seq))
dates = []
for c in h[2:]:
    m = re.fullmatch("disamb_%s_id_([0-9]{8})" % kind, c)
    if not m:
        sys.exit("%s: unexpected column %s" % (name, c))
    dates.append(m.group(1))
if not dates or dates != sorted(set(dates)):
    sys.exit("%s: release columns missing or out of order" % name)
print("\n".join(dates))
' "$key" "$seq" "$kind" "$(basename "$f")" "$(uspto_header "$f")"
}

# uspto_select_persistent <table> <file>
uspto_select_persistent() {
    local t="$1" f="$2" dates n i=3 pairs="" cols d
    dates="$(uspto_persistent_dates "$t" "$f")" || return 1
    n="$(grep -c . <<<"$dates")"
    while read -r d; do
        pairs+="${pairs:+, }(toDate('${d:0:4}-${d:4:2}-${d:6:2}'), c$i)"
        i=$((i + 1))
    done <<<"$dates"
    mapfile -t cols < <(uspto_columns "$t" | cut -f1)
    cat <<SQL
SELECT c1 AS \`${cols[0]}\`, toUInt32(ifNull(toUInt64OrNull(c2), 0)) AS \`${cols[1]}\`,
       kv.1 AS \`${cols[2]}\`, kv.2 AS \`${cols[3]}\`
FROM table
ARRAY JOIN arrayFilter(x -> x.2 != '', [$pairs]) AS kv
WHERE throwIf(toUInt64OrNull(c2) IS NULL OR toUInt64OrNull(c2) > 4294967295, '$t: ${cols[1]} is not a UInt32') = 0
SQL
}

# uspto_count_persistent <source> <release columns> - the non-empty id cells, counted without
# ClickHouse. Ids never contain a quote, so every "" in the file is one empty cell; and nothing in
# these files can hold a newline, so records are lines.
uspto_count_persistent() {
    uspto_cat "$1" | python3 -I -c '
import sys
ncols = int(sys.argv[1])
empty = 0; lines = 0; prev = b""
while True:
    chunk = sys.stdin.buffer.read(1 << 24)
    if not chunk:
        break
    # a "" split across two chunks is found by counting over the last byte of the previous one
    empty += (prev + chunk).count(b"\"\"") - prev.count(b"\"\"")
    lines += chunk.count(b"\n")
    prev = chunk[-1:]
print((lines - 1) * ncols - empty)
' "$2"
}

# ---- loading ------------------------------------------------------------------------------------

# Tables whose rows carry long text. They get small insert blocks: a block of detailed descriptions
# at the default million rows would be tens of gigabytes on a writer shared with everything else.
USPTO_TEXT_TABLES='_claims$|_text$|_abstract$|_gov_interest$|_other_reference$|_rel_app_text$'

uspto_insert_args() {
    if [[ "$1" =~ $USPTO_TEXT_TABLES ]]; then
        CH_INSERT_ARGS=(--max_insert_block_size 20000 --min_insert_block_size_rows 20000
                        --min_insert_block_size_bytes 268435456 --max_memory_usage 16000000000)
    else
        CH_INSERT_ARGS=(--max_insert_block_size 1048576 --min_insert_block_size_rows 1048576
                        --min_insert_block_size_bytes 536870912 --max_memory_usage 16000000000)
    fi
}

# uspto_fetch <url> <file name> <bytes> <dir> -> prints the sources in the zip, "<zip>#<member>", one
# per line. The directory holds nothing but this download; nothing is run from inside it.
uspto_fetch() {
    local url="$1" name="$2" bytes="$3" dir="$4" got
    rm -rf "${dir:?}"; mkdir -p "$dir"
    uspto_get "$url" "$dir/$name" || { warn "$name: download failed"; return 1; }
    got="$(stat -c %s "$dir/$name")"
    if [ "${bytes:-0}" -gt 0 ] && [ "$got" != "$bytes" ]; then
        warn "$name: $got bytes, the listing says $bytes"; return 1
    fi
    unzip -Z1 "$dir/$name" > "$dir/members" || { warn "$name: not a readable zip"; return 1; }
    grep -v '/$' "$dir/members" | sed "s|^|$dir/$name#|"
}

# uspto_stage_file <table> <staging> <source> <year> <qid> <PV|CSV> -> prints "<source rows> <loaded>"
#
# One source file into an empty staging table, refused unless three numbers agree: the records in
# the file (counted without ClickHouse), the rows query_log says the insert wrote, and the rows in
# the staging table.
uspto_stage_file() {
    local t="$1" s="$2" f="$3" year="$4" qid="$5" fmt="$6" sel src loaded staged dates ncols
    local fargs=()
    case "$t" in
        uspto_patents_g_persistent_*|uspto_patents_pg_persistent_*)
            dates="$(uspto_persistent_dates "$t" "$f")" || return 1
            sel="$(uspto_select_persistent "$t" "$f")" || return 1
            src="$(uspto_count_persistent "$f" "$(grep -c . <<<"$dates")")" || return 1
            ncols=$(( $(grep -c . <<<"$dates") + 2 )) ;;
        *)
            uspto_check_header "$t" "$f"
            sel="$(uspto_select "$t" "$year" "$fmt")" || return 1
            src="$(uspto_count_records "$f")" || { warn "$(basename "$f"): could not count its records"; return 1; }
            ncols="$(uspto_source_columns "$t" | tr ',' '\n' | grep -c .)" ;;
    esac
    if [ "$fmt" = PV ]; then fargs=("${USPTO_PV_FMT[@]}"); else fargs=(--input_format_with_names_use_header=0 --input-format=CSVWithNames); fi
    uspto_insert_args "$t"
    uspto_cat "$f" | INSERT_QUERY_ID="$qid" ch_insert_local "$s" "$sel" "${fargs[@]}" --structure "$(uspto_structure "$ncols")" \
            --max_threads 4 --max_block_size 16384 \
        || { warn "$(basename "$f"): the insert failed"; return 1; }
    loaded="$(inserted_rows "$qid")"
    staged="$(ch_query "SELECT count() FROM \`$DB\`.\`$s\`")"
    if [ "$src" != "$loaded" ] || [ "$loaded" != "$staged" ]; then
        warn "$(basename "$f"): the file holds $src, the insert wrote $loaded, staging has $staged"
        return 1
    fi
    echo "$src $loaded"
}

# uspto_ledger_file <table> <build> <release> <plan line> <year> <source rows> <loaded rows>
uspto_ledger_file() {
    local t="$1" b="$2" r="$3" line="$4" year="$5" src="$6" loaded="$7" product name bytes modified
    product="$(cut -f3 <<<"$line")"; name="$(cut -f4 <<<"$line")"
    bytes="$(cut -f5 <<<"$line")"; modified="$(cut -f6 <<<"$line")"
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$t" "$b" "$r" "$product" "$name" "$year" "${bytes:-0}" "$modified" "$src" "$loaded" "$(date -u '+%F %T')" \
    | ch --query "INSERT INTO \`$DB\`.uspto_patents_files
        (table_name, build, release, product, file, file_year, bytes, modified, source_rows, loaded_rows, loaded_at)
        FORMAT TabSeparated"
}

uspto_ledger_build() {
    ch_query "INSERT INTO \`$DB\`.uspto_patents_builds (table_name, build, release, files, rows, swapped_at)
              VALUES ('$1', '$2', '$3', $4, $5, now())" >/dev/null
}

# uspto_plan <catalogue> <out> - one line per file: table, year, product, name, bytes, modified, url.
# The Patent Assignment Dataset's csv.zip is a single line for the pseudo-table `assignment`, which
# loads all six of its tables. A file with no table definition is a table PatentsView has added
# since this was written: it is reported and left out until somebody writes its .sql.
uspto_plan() {
    local cat="$1" out="$2" product name bytes modified url tbl year
    : > "$out"
    while IFS=$'\t' read -r product name bytes modified url; do
        if [ "$product" = ECORSEXC ]; then
            printf 'assignment\t0\t%s\t%s\t%s\t%s\t%s\n' "$product" "$name" "$bytes" "$modified" "$url" >> "$out"
            continue
        fi
        IFS=$'\t' read -r tbl year <<<"$(uspto_file_table "$name")"
        if [ ! -f "$DATASET_DIR/$tbl.sql" ]; then
            warn "$name ($product) has no table definition ($tbl.sql); not loaded"
            continue
        fi
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$tbl" "$year" "$product" "$name" "$bytes" "$modified" "$url" >> "$out"
    done < "$cat"
    [ -s "$out" ] || die "the plan is empty"
}

# uspto_release <table> <plan> - a short hash of what the source has for the table now: the names,
# sizes and modified times of its files. A rebuild is due when it differs from the last swap's.
uspto_release() {
    awk -F'\t' -v t="$1" '$1 == t {print $4, $5, $6}' "$2" | sort | md5sum | cut -c1-16
}

uspto_built_release() {
    ch_query "SELECT argMax(release, swapped_at) FROM \`$DB\`.uspto_patents_builds WHERE table_name = '$1'"
}

# uspto_load_table <table> <plan> - rebuilds one table if its files changed
uspto_load_table() {
    local t="$1" plan="$2" r
    if [ "$t" = assignment ]; then uspto_load_assignment "$plan"; return; fi
    r="$(uspto_release "$t" "$plan")"
    if [ "$(uspto_built_release "$t")" = "$r" ]; then
        log "$t: up to date ($r)"; return 0
    fi
    if awk -F'\t' -v t="$t" '$1 == t && $2 != 0 {f = 1} END {exit !f}' "$plan"; then
        uspto_load_multi "$t" "$plan" "$r"
    else
        uspto_load_single "$t" "$plan" "$r"
    fi
}

# A one-file table: the file into <table>_stage, checked, swapped in whole. The ledger row for the
# file goes in before the swap and the build row after it; a crash between the two leaves a file
# row for a build that was never swapped, which the monitor ignores, and the next run rebuilds the
# table - a replace, so nothing is doubled.
uspto_load_single() {
    local t="$1" plan="$2" r="$3" line b s dir f counts
    line="$(awk -F'\t' -v t="$t" '$1 == t' "$plan")"
    [ "$(grep -c . <<<"$line")" = 1 ] || die "$t: expected one file in the plan"
    b="$r-$(date -u +%s)"
    dir="$WORK_DIR/dl-$t"
    f="$(uspto_fetch "$(cut -f7 <<<"$line")" "$(cut -f4 <<<"$line")" "$(cut -f5 <<<"$line")" "$dir")" || return 1
    [ "$(grep -c . <<<"$f")" = 1 ] || { warn "$t: the zip holds $(grep -c . <<<"$f") files, expected one"; return 1; }
    s="$(create_staging "$t" "${t}_stage")"
    counts="$(uspto_stage_file "$t" "$s" "$f" 0 "uspto-$t-$b" PV)" \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\` $DROP_LIMITS"; rm -rf "${dir:?}"; return 1; }
    rm -rf "${dir:?}"
    uspto_ledger_file "$t" "$b" "$r" "$line" 0 ${counts}
    replace_from_staging "$t" "$s"
    uspto_ledger_build "$t" "$b" "$r" 1 "${counts#* }"
    log "$t: $(printf "%'d" "${counts#* }") rows"
}

# A table of yearly files: each file into <table>_f, checked, moved into <table>_rel; when every file
# is in, <table>_rel is swapped in whole. _rel carries its build id as its table comment, so a resumed
# run knows which build - and so which release of the source - the staged rows belong to even before
# any of them has a ledger row. The ledger row for a file is written after its move, and the resume
# reconciles the two: a year whose rows are in _rel but whose ledger row is missing was moved
# complete (the move is atomic and comes after the check), so its row is written from the staged
# count. Anything else that disagrees, or a _rel from another release, starts the table again.
uspto_load_multi() {
    local t="$1" plan="$2" r="$3" rel="${1}_rel" b="" staged ledger y n line dir f s counts total want
    if table_exists "$rel"; then
        b="$(ch_query "SELECT comment FROM system.tables WHERE database = '$DB' AND name = '$rel'")"
        if [[ "$b" != "$r-"* ]]; then
            warn "$t: $rel belongs to build '${b}', not to release $r"; b=""
        else
            staged="$(ch_query "SELECT file_year, count() FROM \`$DB\`.\`$rel\` GROUP BY file_year ORDER BY 1")"
            ledger="$(ch_query "SELECT file_year, any(loaded_rows) FROM \`$DB\`.uspto_patents_files
                                WHERE table_name = '$t' AND build = '$b' GROUP BY file_year ORDER BY 1")"
            while IFS=$'\t' read -r y n; do
                [ -n "$y" ] || continue
                grep -qx "$y"$'\t'"$n" <<<"$staged" || { warn "$t: $y is in the ledger with $n rows and staged otherwise"; b=""; break; }
            done <<<"$ledger"
            if [ -n "$b" ]; then
                while IFS=$'\t' read -r y n; do
                    [ -n "$y" ] || continue
                    grep -q "^$y"$'\t' <<<"$ledger" && continue
                    line="$(awk -F'\t' -v t="$t" -v y="$y" '$1 == t && $2 == y' "$plan")"
                    [ -n "$line" ] || { warn "$t: $y is staged but no longer in the source"; b=""; break; }
                    log "$t: $y was moved in by an interrupted run before its ledger row; recording its $n rows"
                    uspto_ledger_file "$t" "$b" "$r" "$line" "$y" "$n" "$n"
                done <<<"$staged"
            fi
        fi
        if [ -n "$b" ]; then log "$t: resuming build $b"
        else warn "$t: the half-built $rel cannot be trusted; starting it again"; fi
    fi
    if [ -z "$b" ]; then
        b="$r-$(date -u +%s)"
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$rel\` $DROP_LIMITS"
        ch_query "CREATE TABLE \`$DB\`.\`$rel\` AS \`$DB\`.\`$t\` COMMENT '$b'"
    fi

    while IFS= read -r line; do
        y="$(cut -f2 <<<"$line")"
        [ "$(ch_query "SELECT count() FROM \`$DB\`.uspto_patents_files
                       WHERE table_name = '$t' AND build = '$b' AND file_year = $y")" = 0 ] || continue
        dir="$WORK_DIR/dl-$t"
        f="$(uspto_fetch "$(cut -f7 <<<"$line")" "$(cut -f4 <<<"$line")" "$(cut -f5 <<<"$line")" "$dir")" || return 1
        [ "$(grep -c . <<<"$f")" = 1 ] || { warn "$t: $(cut -f4 <<<"$line") holds more than one file"; return 1; }
        s="$(create_staging "$t" "${t}_f")"
        counts="$(uspto_stage_file "$t" "$s" "$f" "$y" "uspto-$t-$y-$b" PV)" \
            || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\` $DROP_LIMITS"; rm -rf "${dir:?}"; return 1; }
        rm -rf "${dir:?}"
        append_from_staging "$rel" "$s"
        uspto_ledger_file "$t" "$b" "$r" "$line" "$y" ${counts}
        log "$t: $y - $(printf "%'d" "${counts#* }") rows"
    done < <(awk -F'\t' -v t="$t" '$1 == t' "$plan" | sort -t$'\t' -k2,2n)

    total="$(ch_query "SELECT count() FROM \`$DB\`.\`$rel\`")"
    want="$(ch_query "SELECT sum(loaded_rows) FROM \`$DB\`.uspto_patents_files WHERE table_name = '$t' AND build = '$b'")"
    n="$(ch_query "SELECT count() FROM \`$DB\`.uspto_patents_files WHERE table_name = '$t' AND build = '$b'")"
    [ "$total" = "$want" ] || die "$t: $rel holds $total rows and the ledger says $want; not swapping"
    [ "$n" = "$(awk -F'\t' -v t="$t" '$1 == t' "$plan" | wc -l)" ] || die "$t: $n files in the ledger and a different number in the plan"
    replace_from_staging "$t" "$rel"
    uspto_ledger_build "$t" "$b" "$r" "$n" "$total"
    log "$t: $(printf "%'d" "$total") rows from $n yearly files"
}

# The Patent Assignment Dataset: one csv.zip, six tables, each swapped in on its own.
uspto_load_assignment() {
    local plan="$1" line r b dir files m t f s counts todo=0
    line="$(awk -F'\t' '$1 == "assignment"' "$plan")"
    [ "$(grep -c . <<<"$line")" = 1 ] || die "ECORSEXC: expected exactly one csv.zip, found: $(cut -f4 <<<"$line" | paste -sd' ' -)"
    r="$(uspto_release assignment "$plan")"
    for t in "${USPTO_ASSIGNMENT_TABLES[@]}"; do
        [ "$(uspto_built_release "$t")" = "$r" ] || todo=1
    done
    if [ "$todo" = 0 ]; then log "assignment: up to date ($r)"; return 0; fi
    dir="$WORK_DIR/dl-assignment"
    files="$(uspto_fetch "$(cut -f7 <<<"$line")" "$(cut -f4 <<<"$line")" "$(cut -f5 <<<"$line")" "$dir")" || return 1
    for m in "${!USPTO_ASSIGNMENT_TABLES[@]}"; do
        grep -q "[#/]$m\$" <<<"$files" || { warn "assignment: $m is missing from $(cut -f4 <<<"$line")"; rm -rf "${dir:?}"; return 1; }
    done
    while IFS= read -r f; do
        m="${f##*[#/]}"
        t="${USPTO_ASSIGNMENT_TABLES[$m]:-}"
        [ -n "$t" ] || { warn "assignment: $m is a file this loader does not know; not loaded"; continue; }
        [ "$(uspto_built_release "$t")" != "$r" ] || continue
        b="$r-$(date -u +%s)"
        s="$(create_staging "$t" "${t}_stage")"
        counts="$(uspto_stage_file "$t" "$s" "$f" 0 "uspto-$t-$b" CSV)" \
            || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\` $DROP_LIMITS"; rm -rf "${dir:?}"; return 1; }
        uspto_ledger_file "$t" "$b" "$r" "$line" 0 ${counts}
        replace_from_staging "$t" "$s"
        uspto_ledger_build "$t" "$b" "$r" 1 "${counts#* }"
        log "$t: $(printf "%'d" "${counts#* }") rows"
    done <<<"$files"
    rm -rf "${dir:?}"
}

# uspto_run - list every product, plan, and rebuild every table whose files changed.
uspto_run() {
    local cat="$WORK_DIR/catalogue.tsv" plan="$WORK_DIR/plan.tsv" tables rc=0
    rm -f "$(uspto_blocked_marker)"
    uspto_catalogue "$cat"
    uspto_plan "$cat" "$plan"
    tables="$(cut -f1 "$plan" | sort -u)"
    if [ -n "$USPTO_ONLY" ]; then
        tables="$(grep -E "$USPTO_ONLY" <<<"$tables" || true)"
        [ -n "$tables" ] || die "USPTO_ONLY=$USPTO_ONLY matches no table in the plan"
    fi
    log "$(grep -c . <<<"$tables") tables in the plan, $USPTO_JOBS at a time"
    export DATASETS_NO_LOCK=1
    grep . <<<"$tables" | xargs -P "$USPTO_JOBS" -I{} "$DATASET_DIR/populate/run.sh" --unit {} "$plan" || rc=$?
    [ ! -e "$(uspto_blocked_marker)" ] || die "the portal refused us: $(cat "$(uspto_blocked_marker)")"
    [ "$rc" = 0 ] || die "one or more tables failed to load (see above); the others were swapped in"
}
