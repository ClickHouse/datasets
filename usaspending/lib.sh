# USAspending.gov award data: every federal contract and assistance transaction since FY2001.
#
# https://files.usaspending.gov/award_data_archive/ - USAspending.gov is run by the Treasury's
# Bureau of the Fiscal Service under the DATA Act; its data are works of the US Government and
# public domain (17 U.S.C. 105), and its code is CC0. No credentials, no registration.
#
# The archive is an S3 bucket behind files.usaspending.gov that answers a ListBucket request:
# 4,855 objects on 2026-11-28, 97 GB, paginated a thousand at a time. For each fiscal year from
# 2007 to the current one and each award type (Contracts, Assistance) there is one
# FY<year>_All_<type>_Full_<YYYYMMDD>.zip of every transaction with an action date in that year,
# split into CSVs of a million rows; beside them are the same files split by agency
# (FY<year>_<agency>_<type>_Full_...), which are subsets and are not read, and a delta per agency
# and type (FY(All)_..._Delta_...), the changes since the previous generation, which are not
# needed because every generation is complete. 42 _All_ full files, 48 GB of zips, 365 GB of CSV,
# about 245 million rows.
#
# USAspending regenerates the whole archive about once a month - every file of the 2026-11-28
# listing carries 20261106 - so a new generation replaces every fiscal year at once, and the
# loader rebuilds both tables from it. For each kind it fills a build table one fiscal year at a
# time: the year's zip is downloaded, each CSV member streamed through clickhouse-local into a
# staging table of the year's own, the count checked against USAspending's API, and the year
# moved into the build table (append_from_staging) and recorded `staged` in usaspending_files.
# When every year is in, the build table replaces the table readers see (replace_from_staging)
# and the ledger rows are written again as `live`. Interrupted, it resumes at the first year
# without a ledger row; a year that reached the build table but not the ledger is recognised by
# its rows (action_date_fiscal_year leads nothing, but a count on it is cheap) and recorded rather
# than loaded twice. A new generation appearing in the middle of a build discards the build.
#
# Fiscal years 2001-2006 are not in the archive. USAspending holds them - its search API says
# "for data going back to 2000-10-01, use ... the Custom Award Download" - and the bulk_download
# API generates them on request: a POST queues a job, a status URL reports progress and the row
# count, and the zip appears under files.usaspending.gov/generated_downloads/ with the same 297 and
# 116 columns in the same order. Those years are requested once, cached in $STATE_DIR (and
# mirrored to raw/usaspending/ when R2 is configured, because generated downloads expire), and
# requested again when the cached copy is older than USASPENDING_EARLY_MAX_AGE_DAYS. The
# generator fails on big requests (FY2005 contracts, after half an hour) and on some small ones,
# so a year it cannot produce whole is asked for by quarter, a quarter by month, a month in halves
# down to single days, and a day by award type; the pieces must tile the year, and each must load
# exactly the rows USAspending reported for it.
#
# Traps, each handled below:
#   - A download can end early and look complete. curl exited 0 on 853 MB of a 1,225 MB zip and on
#     1,073 MB of 3,232 MB; every zip is now checked against the size in the listing and resumed
#     until it matches.
#   - The CSVs inside are not named after the zip: FY2008_All_Contracts_Full_20261106.zip holds
#     FY2008_All_Contracts_Full_20261107_1.csv to _5.csv. Members are listed, not guessed.
#   - Every CSV member has its own header line, which is compared, name for name, with the table
#     definition (lower-cased, '-' as '_') before the member is read by position.
#   - Amounts are sometimes in scientific notation (1.2E7, 2.265732673437E10); toDecimal64OrNull
#     reads those exactly. Dates reach 9008-09-22 and 1008-09-10 (typos kept as filed, Date32).
#   - Every conversion that fails on a non-empty value stops the load rather than becoming a NULL,
#     and every row must carry the fiscal year of the file it came from.

USASPENDING_LISTING="${USASPENDING_LISTING:-https://files.usaspending.gov/award_data_archive/}"
USASPENDING_API="${USASPENDING_API:-https://api.usaspending.gov/api/v2}"
USASPENDING_UA="${USASPENDING_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
USASPENDING_FIRST_FY="${USASPENDING_FIRST_FY:-2001}"
USASPENDING_ARCHIVE_FIRST_FY="${USASPENDING_ARCHIVE_FIRST_FY:-2007}"
USASPENDING_EARLY_MAX_AGE_DAYS="${USASPENDING_EARLY_MAX_AGE_DAYS:-90}"
# Fiscal years from this one on are asked for by quarter from the start. A whole FY2005 failed on
# USAspending's side after half an hour on 2026-11-30 (FY2004, 2.0 M rows, was the largest year it
# produced), and every failed attempt costs them that much again.
USASPENDING_SPLIT_FROM_FY="${USASPENDING_SPLIT_FROM_FY:-2005}"
# A month or less that USAspending fails to generate is asked for once more after this pause.
USASPENDING_EARLY_RETRY_WAIT="${USASPENDING_EARLY_RETRY_WAIT:-900}"
# One kind at a time by default; 2 builds contracts and assistance side by side. Each is a single
# stream of inserts into a wide table, so two is the most the shared writer should see from here.
USASPENDING_JOBS="${USASPENDING_JOBS:-1}"
# Wide rows (2 KB of CSV each): a 256 MB block is ~130,000 rows, and one insert thread keeps the
# writer's memory for this load to a few blocks.
USASPENDING_INSERT_ARGS=(--max_insert_threads=1 --min_insert_block_size_rows=1000000 --min_insert_block_size_bytes=268435456)

# The award type codes of a kind, as the API's filters take them. F001-F010 are assistance types
# that began in FY2026: 627,352 of the 5,284,625 FY2026 assistance rows in the 2026-11-06 archive
# carry one (F001-F007, F010), and without them the API's count was 4,656,918, 12% under the
# archive, which stopped the load. With them it is 5,382,004.
usaspending_award_types() {
    case "$1" in
        contracts)  echo '"A","B","C","D","IDV_A","IDV_B","IDV_B_A","IDV_B_B","IDV_B_C","IDV_C","IDV_D","IDV_E"' ;;
        assistance) echo '"02","03","04","05","06","07","08","09","10","11","-1","F001","F002","F003","F004","F005","F006","F007","F008","F009","F010"' ;;
        *) die "unknown kind $1" ;;
    esac
}
usaspending_current_fy() { date -u +'%Y %m' | awk '{print $1 + ($2 >= 10)}'; }

# usaspending_listing -> "<file>\t<size>" for the newest full file of every fiscal year and kind.
#
# From the API behind USAspending's own download page. The bucket used to answer a plain listing
# at $USASPENDING_LISTING; since 2026-12-07 that is a 403 and only the files themselves are served,
# each with its size on a HEAD. Dies if any request fails: a listing that came back short would
# otherwise look like an archive with nothing new in it.
usaspending_listing() {
    python3 -I - "$USASPENDING_API/bulk_download/list_monthly_files/" "$USASPENDING_LISTING" "$USASPENDING_UA" \
        "$USASPENDING_ARCHIVE_FIRST_FY" "$(usaspending_current_fy)" > "$WORK_DIR/listing.tsv.new" <<'PY' \
        || die "could not list the archive through the USAspending API"
import json, re, sys, time, urllib.request
api, files, ua, first, cur = sys.argv[1:4] + [int(x) for x in sys.argv[4:6]]

def ask(req):
    for i in range(6):
        try:
            return urllib.request.urlopen(req, timeout=120)
        except Exception as e:
            if i == 5:
                raise
            print("%s: %s; trying again" % (req.full_url, e), file=sys.stderr)
            time.sleep(10 * 2 ** i)

for year in range(first, cur + 1):
    for kind in ("contracts", "assistance"):
        body = json.dumps({"agency": "all", "fiscal_year": year, "type": kind}).encode()
        req = urllib.request.Request(api, body, {"Content-Type": "application/json", "User-Agent": ua})
        # The answer also carries a "FY(All)_..._Delta_" file, which is not a year.
        names = sorted(f["file_name"] for f in json.load(ask(req))["monthly_files"]
                       if re.fullmatch(r"FY%d_All_%s_Full_\d{8}\.zip" % (year, kind.capitalize()), f["file_name"]))
        if not names:
            continue
        head = ask(urllib.request.Request(files + names[-1], method="HEAD", headers={"User-Agent": ua}))
        print("%s\t%d" % (names[-1], int(head.headers["Content-Length"])))
PY
    mv "$WORK_DIR/listing.tsv.new" "$WORK_DIR/listing.tsv"
    cat "$WORK_DIR/listing.tsv"
}

# usaspending_generation <listing> -> "<YYYYMMDD>" when every closed fiscal year of both kinds is
# there from one generation, empty while USAspending is part way through publishing a new one. The
# fiscal year in progress is loaded when the generation has it and not required: the first
# generation after 1 October may not have the new year yet.
#
# A generation was one date on every file until 2026-11; the December one was written over five
# days, FY2007 dated 20261215 and FY2026 20261219. So it is files within ten days of each other -
# generations are a month apart - and it is named after the newest.
usaspending_generation() {
    local cur; cur="$(usaspending_current_fy)"
    python3 -I - "$1" "$USASPENDING_ARCHIVE_FIRST_FY" "$cur" <<'PY'
import datetime, re, sys
first, cur = int(sys.argv[2]), int(sys.argv[3])
have = {}
for line in open(sys.argv[1]):
    m = re.fullmatch(r"FY(\d{4})_All_(Contracts|Assistance)_Full_(\d{8})\.zip", line.split("\t")[0])
    if m:
        have[(int(m.group(1)), m.group(2))] = m.group(3)
want = {(y, k) for y in range(first, cur) for k in ("Contracts", "Assistance")}
day = lambda s: datetime.datetime.strptime(s, "%Y%m%d")
if want <= set(have):
    closed = [have[w] for w in want]
    if (day(max(closed)) - day(min(closed))).days <= 10:
        now = [g for g in have.values() if (day(g) - day(min(closed))).days <= 10]
        print(max(now))
PY
}

# usaspending_columns <kind> -> the table's column names, in order, from its .sql
usaspending_columns() {
    sed -n -E 's/^    `?([a-z0-9_]+)`? .*/\1/p' "$DATASET_DIR/usaspending_$1.sql"
}

# usaspending_check_header <zip> <member> <kind> - dies unless the member's header is the table's
usaspending_check_header() {
    local got want
    got="$(python3 -I -c '
import sys, zipfile
line = zipfile.ZipFile(sys.argv[1]).open(sys.argv[2]).readline().decode("utf-8").rstrip("\r\n")
print("\n".join(c.lower().replace("-", "_") for c in line.split(",")))' "$1" "$2")" \
        || die "$2: could not read its header"
    want="$(usaspending_columns "$3")"
    [ "$got" = "$want" ] || die "$2: the header is not the one usaspending_$3.sql expects:
$(diff <(echo "$want") <(echo "$got") | head -20)"
}

# usaspending_select <kind> <fiscal year> -> the SELECT for clickhouse-local over stdin (table
# `table`, every column a String named c1..cN), generated from the table definition: the type of
# each column decides its conversion, so the two cannot drift apart.
usaspending_select() {
    python3 -I - "$DATASET_DIR/usaspending_$1.sql" "$2" <<'PY'
import re, sys
cols = []
for line in open(sys.argv[1]):
    m = re.match(r"^    `?([a-z0-9_]+)`? (.+?)(?: COMMENT '.*')?,?$", line.rstrip("\n"))
    if m:
        cols.append((m.group(1), m.group(2)))
fy = int(sys.argv[2])

def checked(value, bad, what):
    # The value, but the whole insert fails if `bad` holds for any row.
    return "tupleElement((%s, throwIf(%s, '%s')), 1)" % (value, bad, what.replace("'", ""))

out = []
for i, (name, typ) in enumerate(cols, 1):
    c = "c%d" % i
    if typ in ("String", "LowCardinality(String)"):
        e = c
    elif typ == "Bool":
        e = checked("%s = 't'" % c, "%s NOT IN ('t', 'f', '')" % c, name + " is not t/f")
    elif typ == "UInt16" and name == "action_date_fiscal_year":
        e = checked("toUInt16OrZero(%s)" % c, "%s != '%d'" % (c, fy), "a row of another fiscal year than %d" % fy)
    elif typ == "Nullable(UInt32)":
        e = checked("toUInt32OrNull(%s)" % c, "%s != '' AND toUInt32OrNull(%s) IS NULL" % (c, c), name + " is not a count")
    elif typ.startswith("Nullable(Decimal(") or typ.startswith("Decimal("):
        p, s = map(int, re.search(r"Decimal\((\d+), (\d+)\)", typ).groups())
        f = "toDecimal64OrNull" if p > 9 else "toDecimal32OrNull"
        v = "%s(%s, %d)" % (f, c, s)
        if not typ.startswith("Nullable"):
            v = "ifNull(%s, 0)" % v
        e = checked(v, "%s != '' AND %s(%s, %d) IS NULL" % (c, f, c, s), name + " is not a number")
    elif typ in ("Date32", "Nullable(Date32)"):
        v = "toDate32OrNull(substring(%s, 1, 10))" % c
        bad = "%s != '' AND %s IS NULL" % (c, v)
        if typ == "Date32":
            v, bad = "assumeNotNull(%s)" % v, "%s IS NULL" % v
        e = checked(v, bad, name + " is not a date")
    elif typ.startswith("Nullable(DateTime64("):
        v = "parseDateTime64BestEffortOrNull(%s, 6, 'UTC')" % c
        e = checked(v, "%s != '' AND %s IS NULL" % (c, v), name + " is not a timestamp")
    else:
        sys.exit("no conversion for %s %s" % (name, typ))
    out.append("    %s AS `%s`" % (e, name))
print("SELECT\n" + ",\n".join(out) + "\nFROM table")
PY
}
usaspending_structure() {
    local n; n="$(usaspending_columns "$1" | wc -l)"
    seq 1 "$n" | sed 's/.*/c& String/' | paste -sd, -
}

# usaspending_download <url> <dest> <size> - resumes until the file is exactly <size> bytes
usaspending_download() {
    local url="$1" dest="$2" size="$3" try have
    for try in 1 2 3 4 5 6 7 8 9 10; do
        curl -sS -C - --max-time 7200 -A "$USASPENDING_UA" -o "$dest" "$url" 2>/dev/null || true
        have="$(stat -c %s "$dest" 2>/dev/null || echo 0)"
        [ "$have" != "$size" ] || return 0
        if [ "$have" -gt "$size" ]; then rm -f "$dest"; fi
        warn "$(basename "$dest"): $have of $size bytes after attempt $try; resuming"
        sleep $((try * 30))
    done
    touch "$WORK_DIR/blocked"
    die "$(basename "$dest"): could not download it whole ($have of $size bytes)"
}

# usaspending_api_count <kind> <fiscal year> -> USAspending's own transaction count, or empty
# where the API will not count (before FY2008: "start_date falls before the earliest available
# search date of 2007-10-01").
usaspending_api_count() {
    local kind="$1" fy="$2"
    [ "$fy" -ge 2008 ] || return 0
    curl -fsS --retry 5 --retry-delay 10 --max-time 300 -A "$USASPENDING_UA" \
        -H 'Content-Type: application/json' -X POST "$USASPENDING_API/download/count/" \
        -d "{\"filters\":{\"time_period\":[{\"start_date\":\"$((fy - 1))-10-01\",\"end_date\":\"$fy-09-30\"}],\"award_type_codes\":[$(usaspending_award_types "$kind")]}}" \
        | python3 -I -c 'import json, sys; print(json.load(sys.stdin)["calculated_transaction_count"])' \
        || die "could not ask the API how many $kind transactions FY$fy has"
}

# usaspending_early_request <kind> <start> <end> <dest zip> [award type] - asks the bulk_download
# API for every <kind> transaction (or only those of one award type code) with an action date from
# <start> to <end>, both inclusive, waits for it and downloads it whole to <dest zip>, with the row
# count USAspending reported in <dest zip>.rows.
# Returns 2 when USAspending's job fails (it does for big periods; see usaspending_early_pieces)
# and dies on anything else.
usaspending_early_request() {
    local kind="$1" s="$2" e="$3" dest="$4" type="${5:-}" req status file url rows state size t0 ok types what
    types="$(usaspending_award_types "$kind")"
    what="$kind $s..$e"
    if [ -n "$type" ]; then types="\"$type\""; what="$kind of type $type $s..$e"; fi
    log "$what: asking USAspending to generate a custom download"
    req="$(curl -fsS --retry 5 --retry-delay 10 --max-time 300 -A "$USASPENDING_UA" \
        -H 'Content-Type: application/json' -X POST "$USASPENDING_API/bulk_download/awards/" \
        -d "{\"filters\":{\"prime_award_types\":[$types],\"date_type\":\"action_date\",\"date_range\":{\"start_date\":\"$s\",\"end_date\":\"$e\"},\"agencies\":[{\"type\":\"awarding\",\"tier\":\"toptier\",\"name\":\"All\"}]},\"file_format\":\"csv\"}")" \
        || die "$what: the bulk_download request failed"
    file="$(python3 -I -c 'import json, sys; print(json.loads(sys.argv[1])["file_name"])' "$req")" \
        || die "$what: unexpected answer to the bulk_download request: $(head -c 300 <<<"$req")"
    t0="$(date +%s)" ok="$(date +%s)"
    while :; do
        sleep 60
        # The API itself goes away now and then (TLS connections cut on 2026-12-03, for everyone);
        # the job carries on meanwhile, so an hour of failed polls is waited out, not a reason to
        # throw away half an hour of USAspending's work.
        if ! status="$(curl -fsS --retry 5 --retry-delay 10 --retry-all-errors --max-time 300 -A "$USASPENDING_UA" \
                       "$USASPENDING_API/download/status?file_name=$file")"; then
            [ $(( $(date +%s) - ok )) -lt 3600 ] || die "$what: the status request has failed for an hour"
            continue
        fi
        ok="$(date +%s)"
        state="$(python3 -I -c 'import json, sys; print(json.loads(sys.argv[1])["status"])' "$status")"
        case "$state" in
            finished) break ;;
            failed)
                warn "$what: USAspending could not generate the download after $(( $(date +%s) - t0 ))s: $(head -c 300 <<<"$status")"
                return 2 ;;
        esac
        [ $(( $(date +%s) - t0 )) -lt $((12 * 3600)) ] || die "$what: the download was not ready after 12 hours"
    done
    url="$(python3 -I -c 'import json, sys; print(json.loads(sys.argv[1])["file_url"])' "$status")"
    rows="$(python3 -I -c 'import json, sys; print(json.loads(sys.argv[1])["total_rows"])' "$status")"
    size="$(curl -fsSI -A "$USASPENDING_UA" "$url" | tr -d '\r' | sed -n -E 's/^[Cc]ontent-[Ll]ength: *([0-9]+)$/\1/p' | tail -1)"
    [ -n "$size" ] || die "$what: no size for $url"
    usaspending_download "$url" "$dest.part" "$size"
    mv -f "$dest.part" "$dest"
    echo "$rows" > "$dest.rows"
    log "$what: $(printf "%'d" "$rows") rows generated in $(( $(date +%s) - t0 ))s"
}

# usaspending_split <start> <end> <depth> -> "<start>,<end>" sub-periods that tile the period
# exactly: calendar quarters (three months from <start>) at depth 0, calendar months at depth 1,
# and two halves from depth 2 on, down to single days.
usaspending_split() {
    python3 -I - "$@" <<'PY'
import datetime as dt, sys
s, e = dt.date.fromisoformat(sys.argv[1]), dt.date.fromisoformat(sys.argv[2])
if int(sys.argv[3]) >= 2:
    mid = s + (e - s) // 2
    print("%s,%s" % (s, mid))
    if mid < e:
        print("%s,%s" % (mid + dt.timedelta(days=1), e))
    sys.exit(0)
step = 3 if sys.argv[3] == "0" else 1
cur = s
while cur <= e:
    m = cur.month - 1 + step
    nxt = dt.date(cur.year + m // 12, m % 12 + 1, 1)
    print("%s,%s" % (cur, min(nxt - dt.timedelta(days=1), e)))
    cur = nxt
PY
}

# usaspending_early_piece <kind> <fiscal year> <start> <end> <depth> [award type] -> one
# "<zip>\t<rows>\t<start>\t<end>\t<award type or All>" line per piece that covers the period, cached.
#
# A whole fiscal year is asked for first. USAspending's generator fails on the bigger ones -
# FY2001-2004 contracts (0.6 to 2.0 M rows) came back, FY2005 failed after half an hour with
# "An error occurred." and total_rows 0 - so a failed period is split into quarters, a failed
# quarter into months, and a failed month in halves, down to single days. Not every failure is
# size, or even lasting: August 2006 contracts failed after seven minutes on 2026-12-01 and came
# back whole (436,750 rows, eleven minutes) on 2026-12-03. So a month or less that fails is asked
# for once more, USASPENDING_EARLY_RETRY_WAIT seconds later, before it is split. A day that still
# fails is asked for one award type at a time - every transaction has exactly one, so the union
# of the types is the day - and a day and type that fails twice stops the load, naming both. The
# failure of a year or a quarter is remembered for USASPENDING_EARLY_MAX_AGE_DAYS, so a rerun goes
# straight to the pieces instead of making USAspending spend another half hour on a job that will
# probably fail again; a smaller period is cheap to ask for, so its failures are not remembered.
usaspending_early_piece() {
    local kind="$1" fy="$2" s="$3" e="$4" depth="$5" type="${6:-}" dir name cached dest rc sub tried what t
    dir="$STATE_DIR/early"; mkdir -p "$dir"
    name="FY${fy}_${kind}_${s}_${e}${type:+_type$type}"
    what="$kind $s..$e${type:+ of type $type}"
    cached="$(find "$dir" -name "${name}_[0-9]*.zip" -mtime "-$USASPENDING_EARLY_MAX_AGE_DAYS" | sort | tail -1)"
    # Whole years cached before the loader split periods were named FY<year>_<kind>_<YYYYMMDD>.zip.
    if [ -z "$cached" ] && [ "$depth" = 0 ]; then
        cached="$(find "$dir" -regextype posix-extended -regex ".*/FY${fy}_${kind}_[0-9]{8}\.zip" \
                  -mtime "-$USASPENDING_EARLY_MAX_AGE_DAYS" | sort | tail -1)"
    fi
    if [ -n "$cached" ] && [ -s "$cached.rows" ]; then
        printf '%s\t%s\t%s\t%s\t%s\n' "$cached" "$(cat "$cached.rows")" "$s" "$e" "${type:-All}"
        return 0
    fi
    rc=2 tried=0
    if [ "$depth" = 0 ] && [ "$fy" -ge "$USASPENDING_SPLIT_FROM_FY" ]; then
        log "$kind FY$fy: asking for quarters rather than the whole year (USASPENDING_SPLIT_FROM_FY=$USASPENDING_SPLIT_FROM_FY)"
    elif [ "$depth" -le 1 ] && [ -n "$(find "$dir" -name "$name.failed" -mtime "-$USASPENDING_EARLY_MAX_AGE_DAYS")" ]; then
        log "$what: USAspending failed to generate this on $(date -u -r "$dir/$name.failed" +%F); splitting it"
    elif [ -z "$type" ] && [ -n "$(find "$dir" -name "FY${fy}_${kind}_${s}_*.zip" ! -name "${name}_[0-9]*" \
                                      -mtime "-$USASPENDING_EARLY_MAX_AGE_DAYS" | head -1)" ]; then
        # Smaller pieces from this day on are cached: this period was split before. Split it again
        # rather than ask for it whole; whatever is not cached is asked for below.
        log "$what: already cached in smaller pieces; splitting it"
    else
        dest="$dir/${name}_$(date -u +%Y%m%d).zip"
        tried=1
        usaspending_early_request "$kind" "$s" "$e" "$dest" "$type" && rc=0 || rc=$?
        if [ "$rc" = 2 ] && [ "$depth" -ge 2 ]; then
            log "$what: asking once more in $USASPENDING_EARLY_RETRY_WAIT s"
            sleep "$USASPENDING_EARLY_RETRY_WAIT"
            dest="$dir/${name}_$(date -u +%Y%m%d).zip"
            usaspending_early_request "$kind" "$s" "$e" "$dest" "$type" && rc=0 || rc=$?
        fi
        [ "$rc" = 0 ] || [ "$rc" = 2 ] || die "$what: the custom download failed"
    fi
    if [ "$rc" = 0 ]; then
        rm -f "$dir/$name.failed"
        find "$dir" -name "${name}_[0-9]*.zip*" ! -name "$(basename "$dest")*" -delete
        r2_upload "$dest" "$(r2_raw_prefix "early/$(basename "$dest")")" || warn "could not mirror $(basename "$dest")"
        printf '%s\t%s\t%s\t%s\t%s\n' "$dest" "$(cat "$dest.rows")" "$s" "$e" "${type:-All}"
        return 0
    fi
    if [ "$tried" = 1 ] && [ "$depth" -le 1 ]; then touch "$dir/$name.failed"; fi
    if [ -n "$type" ]; then
        die "$kind: USAspending failed twice to generate the transactions of award type $type dated $s, alone. The search API starts at 2007-10-01; the only other complete source is the full database dump (files.usaspending.gov/database_download/usaspending-db_<date>.zip, a 177 GB PostgreSQL archive), which this loader does not read"
    fi
    if [ "$s" = "$e" ]; then
        log "$what: a single day USAspending cannot generate; asking for it one award type at a time"
        for t in $(usaspending_award_types "$kind" | tr -d '"' | tr ',' ' '); do
            usaspending_early_piece "$kind" "$fy" "$s" "$e" $((depth + 1)) "$t"
        done
        return 0
    fi
    for sub in $(usaspending_split "$s" "$e" "$depth"); do
        usaspending_early_piece "$kind" "$fy" "${sub%,*}" "${sub#*,}" $((depth + 1))
    done
}

# usaspending_early_pieces <kind> <fiscal year> -> the pieces of the year, checked to tile it: the
# first starts on 1 October, each starts the day after the one before it ends (the API's date
# range includes both ends), and the last ends on 30 September; a day asked for by award type has
# one piece for each type of the kind and nothing else.
usaspending_early_pieces() {
    local kind="$1" fy="$2" out
    out="$(usaspending_early_piece "$kind" "$fy" "$((fy - 1))-10-01" "$fy-09-30" 0)" || die "FY$fy $kind: no custom download"
    python3 -I -c '
import collections, datetime as dt, sys
fy, types = int(sys.argv[1]), sorted(sys.argv[3].replace("\"", "").split(","))
groups = collections.defaultdict(list)
for l in sys.argv[2].splitlines():
    if l:
        f = l.split("\t")
        groups[(dt.date.fromisoformat(f[2]), dt.date.fromisoformat(f[3]))].append(f[4])
pieces = sorted(groups)
ok = bool(pieces) and pieces[0][0] == dt.date(fy - 1, 10, 1) and pieces[-1][1] == dt.date(fy, 9, 30)
ok = ok and all(s <= e for s, e in pieces)
ok = ok and all(b[0] == a[1] + dt.timedelta(days=1) for a, b in zip(pieces, pieces[1:]))
ok = ok and all(g == ["All"] or (sorted(g) == types and s == e) for (s, e), g in groups.items())
sys.exit(0 if ok else 1)' "$fy" "$out" "$(usaspending_award_types "$kind")" \
        || die "FY$fy $kind: the pieces do not tile the fiscal year: $(cut -f3,4,5 <<<"$out" | tr '\n\t' ' -')"
    printf '%s\n' "$out"
}

# usaspending_load_zip <kind> <fiscal year> <zip> <stage> <query id prefix> -> rows inserted
usaspending_load_zip() {
    local kind="$1" fy="$2" zip="$3" stage="$4" qp="$5" member n=0 rows total=0 sel struct members
    # Read by ch_insert_local, which sees this function's locals.
    local -a CH_INSERT_ARGS=("${USASPENDING_INSERT_ARGS[@]}")
    sel="$(usaspending_select "$kind" "$fy")" || die "could not build the SELECT for $kind"
    struct="$(usaspending_structure "$kind")"
    mapfile -t members < <(unzip -Z1 "$zip" | grep -E '\.csv$')
    for member in ${members[@]+"${members[@]}"}; do
        n=$((n + 1))
        usaspending_check_header "$zip" "$member" "$kind"
        if ! unzip -p "$zip" "$member" \
            | INSERT_QUERY_ID="$qp-$n" ch_insert_local "$stage" "$sel" \
                --input-format CSV --structure "$struct" --input_format_csv_skip_first_lines=1 \
                --max_memory_usage 8000000000; then
            die "FY$fy $kind: the insert of $member failed"
        fi
        rows="$(inserted_rows "$qp-$n")"
        [ "${rows:-0}" -gt 0 ] || die "FY$fy $kind: $member inserted nothing"
        total=$((total + rows))
        log "FY$fy $kind: $member $(printf "%'d" "$rows") rows"
    done
    [ "$n" -gt 0 ] || die "FY$fy $kind: $(basename "$zip") holds no CSV"
    echo "$total $n"
}

# usaspending_build_kind <kind> <generation> - fills the build table year by year, then swaps
usaspending_build_kind() {
    local kind="$1" gen="$2" t="usaspending_$1" build="usaspending_$1_build" gd cur fy file size zip
    local stage rows ncsv api staged have early api_rows tag
    gd="${gen:0:4}-${gen:4:2}-${gen:6:2}"
    cur="$(usaspending_current_fy)"
    tag="$(tr 'a-z' 'A-Z' <<<"${kind:0:1}")${kind:1}"
    # A build table of another generation is thrown away; its years would mix two snapshots.
    if table_exists "$build" && [ "$(cat "$STATE_DIR/build-$kind" 2>/dev/null)" != "$gen" ]; then
        log "$build holds generation $(cat "$STATE_DIR/build-$kind" 2>/dev/null || echo unknown); starting $gen afresh"
        ch_query "DROP TABLE \`$DB\`.\`$build\` $DROP_LIMITS"
    fi
    if ! table_exists "$build"; then
        ch_query "CREATE TABLE \`$DB\`.\`$build\` AS \`$DB\`.\`$t\`"
        echo "$gen" > "$STATE_DIR/build-$kind"
    fi
    for ((fy = USASPENDING_FIRST_FY; fy <= cur; fy++)); do
        staged="$(ch_query "SELECT count() FROM \`$DB\`.usaspending_files FINAL
                            WHERE generation = '$gd' AND kind = '$kind' AND fiscal_year = $fy AND status = 'staged'")"
        [ "$staged" = 0 ] || continue
        # Moved into the build table by a run that died before writing the ledger: record it.
        have="$(ch_query "SELECT count() FROM \`$DB\`.\`$build\` WHERE action_date_fiscal_year = $fy")"
        if [ "$have" != 0 ]; then
            warn "FY$fy $kind: $have rows are in $build without a ledger row; recording them"
            ch_query "INSERT INTO \`$DB\`.usaspending_files (generation, kind, fiscal_year, file, zip_bytes, csv_files, rows, api_count, status, updated_at)
                      VALUES ('$gd', '$kind', $fy, '(recovered)', 0, 0, $have, NULL, 'staged', now())"
            continue
        fi
        stage="$(create_staging "$t" "${t}_fy$fy")"
        api_rows=""
        if [ "$fy" -lt "$USASPENDING_ARCHIVE_FIRST_FY" ]; then
            # Custom downloads, one or more pieces that tile the year. Each piece must load exactly
            # the rows USAspending said it generated, and after all of them each date range must
            # hold exactly the rows of its pieces (several for a day asked for by award type) - so
            # no piece overlapped another or strayed outside.
            local pieces piece_out prows ps pe ptype r n i=0
            pieces="$(usaspending_early_pieces "$kind" "$fy")" || die "FY$fy $kind: no custom download"
            rows=0; ncsv=0; api_rows=0; size=0; file=""
            while IFS=$'\t' read -r zip prows ps pe ptype; do
                i=$((i + 1))
                # A day, or a day's award type, can be empty; its CSV is a header alone.
                if [ "$prows" = 0 ]; then
                    file="${file:+$file }$(basename "$zip")"
                    continue
                fi
                piece_out="$(usaspending_load_zip "$kind" "$fy" "$zip" "$stage" "usaspending-$kind-$gen-$fy-p$i-$(date -u +%s)")" \
                    || die "FY$fy $kind: the load of $(basename "$zip") failed"
                read -r r n <<<"$piece_out"
                [ "$r" = "$prows" ] || die "FY$fy $kind: $(basename "$zip") loaded $r rows; USAspending generated $prows"
                rows=$((rows + r)); ncsv=$((ncsv + n)); api_rows=$((api_rows + prows))
                size=$((size + $(stat -c %s "$zip")))
                file="${file:+$file }$(basename "$zip")"
            done <<<"$pieces"
            [ "$rows" = "$api_rows" ] || die "FY$fy $kind: loaded $rows rows; the pieces' counts sum to $api_rows"
            while IFS=$'\t' read -r ps pe prows; do
                [ "$(ch_query "SELECT count() FROM \`$DB\`.\`$stage\` WHERE action_date BETWEEN '$ps' AND '$pe'")" = "$prows" ] \
                    || die "FY$fy $kind: $stage does not hold exactly $prows rows dated $ps..$pe"
            done < <(awk -F'\t' '{ n[$3 "\t" $4] += $2 } END { for (k in n) print k "\t" n[k] }' <<<"$pieces")
            [ "$i" = 1 ] || log "FY$fy $kind: $i pieces, $(printf "%'d" "$rows") rows"
        else
            file="$(cut -f1 "$WORK_DIR/listing.tsv" | grep -E "^FY${fy}_All_${tag}_Full_[0-9]{8}\.zip$" | tail -1 || true)"
            size="$([ -z "$file" ] || awk -F'\t' -v k="$file" '$1 == k {print $2}' "$WORK_DIR/listing.tsv")"
            if [ -z "$size" ] && [ "$fy" = "$cur" ]; then
                log "FY$fy $kind: not in generation $gen yet"
                ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`"
                continue
            fi
            [ -n "$size" ] || die "FY$fy $kind: no file in the listing"
            zip="$WORK_DIR/$file"
            log "FY$fy $kind: downloading $file ($(numfmt --to=iec "$size"))"
            usaspending_download "$USASPENDING_LISTING$file" "$zip" "$size"
            local load_out
            load_out="$(usaspending_load_zip "$kind" "$fy" "$zip" "$stage" "usaspending-$kind-$gen-$fy-$(date -u +%s)")" \
                || die "FY$fy $kind: the load failed"
            read -r rows ncsv <<<"$load_out"
            rm -f "$zip"
        fi
        [ "$(ch_query "SELECT count() FROM \`$DB\`.\`$stage\`")" = "$rows" ] \
            || die "FY$fy $kind: $stage does not hold the $rows rows that were inserted"
        if [ -n "$api_rows" ]; then api="$api_rows"
        else api="$(usaspending_api_count "$kind" "$fy")" || die "FY$fy $kind: no count from the API"
        fi
        # The archive is a snapshot and the API is live: a closed year differs by the corrections of
        # the weeks between them (99 in 4.5 million for FY2008 contracts), the current year by
        # everything reported since. Closed years have to agree to within half a per cent - except
        # one that closed less than 180 days before the archive was generated, which agencies are
        # still reporting into (DoD reports contracts 90 days late): FY2026 contracts were 5,492,319
        # in the 2026-11-06 archive and 5,926,356 in the API on 2026-12-03, 7.3% short. Such a year
        # may be up to 15% short of the API, never over it.
        if [ -n "$api" ] && [ "$fy" -lt "$cur" ]; then
            python3 -I -c '
import datetime as dt, sys
r, a, fy, gd = int(sys.argv[1]), int(sys.argv[2]), int(sys.argv[3]), dt.date.fromisoformat(sys.argv[4])
if gd < dt.date(fy, 9, 30) + dt.timedelta(days=180):
    sys.exit(0 if a * 0.85 <= r <= a + max(1000, a * 0.005) else 1)
sys.exit(0 if abs(r - a) <= max(1000, a * 0.005) else 1)' "$rows" "$api" "$fy" "$gd" \
                || die "FY$fy $kind: loaded $rows rows but USAspending counts $api (archive generated $gd)"
        fi
        append_from_staging "$build" "$stage"
        ch_query "INSERT INTO \`$DB\`.usaspending_files (generation, kind, fiscal_year, file, zip_bytes, csv_files, rows, api_count, status, updated_at)
                  VALUES ('$gd', '$kind', $fy, '$file', $size, $ncsv, $rows, ${api:-NULL}, 'staged', now())"
        log "FY$fy $kind: $(printf "%'d" "$rows") rows staged (USAspending counts ${api:-n/a})"
    done
    # Every year is in; the build must hold exactly what the ledger says it does.
    rows="$(ch_query "SELECT sum(rows) FROM \`$DB\`.usaspending_files FINAL WHERE generation = '$gd' AND kind = '$kind'")"
    have="$(ch_query "SELECT count() FROM \`$DB\`.\`$build\`")"
    [ "$rows" = "$have" ] || die "$build holds $have rows and the ledger $rows; not swapping"
    # A smoke test that started later than FY2001 has built part of the table; swapping it in would
    # replace the whole table with that part.
    if [ "$USASPENDING_FIRST_FY" != 2001 ]; then
        log "$build: FY$USASPENDING_FIRST_FY onwards staged for the smoke test; not swapping a partial table in"
        return 0
    fi
    replace_from_staging "$t" "$build" "${USASPENDING_REPLACE_MODE:-copy}"
    rm -f "$STATE_DIR/build-$kind"
    ch_query "INSERT INTO \`$DB\`.usaspending_files (generation, kind, fiscal_year, file, zip_bytes, csv_files, rows, api_count, status, updated_at)
              SELECT generation, kind, fiscal_year, file, zip_bytes, csv_files, rows, api_count, 'live', now()
              FROM \`$DB\`.usaspending_files FINAL WHERE generation = '$gd' AND kind = '$kind'"
    log "$t: generation $gen live, $(printf "%'d" "$have") rows"
}

# usaspending_run [force] - build any kind whose live generation is not the newest complete one
usaspending_run() {
    local force="${1:-0}" gen gd kind live pids=() rc=0
    rm -f "$WORK_DIR/blocked"
    usaspending_listing > /dev/null
    gen="$(usaspending_generation "$WORK_DIR/listing.tsv")"
    if [ -z "$gen" ]; then
        log "no generation of the archive is complete yet (USAspending is publishing one); trying again later"
        return 0
    fi
    gd="${gen:0:4}-${gen:4:2}-${gen:6:2}"
    log "archive generation $gen"
    for kind in ${USASPENDING_KINDS:-contracts assistance}; do
        live="$(ch_query "SELECT count() FROM \`$DB\`.usaspending_files FINAL
                          WHERE generation = '$gd' AND kind = '$kind' AND status = 'live'")"
        if [ "$live" != 0 ] && [ "$force" != 1 ]; then
            log "$kind: generation $gen is already live"
            continue
        fi
        if [ "$USASPENDING_JOBS" -gt 1 ]; then
            usaspending_build_kind "$kind" "$gen" & pids+=($!)
        else
            usaspending_build_kind "$kind" "$gen"
        fi
    done
    for p in ${pids[@]+"${pids[@]}"}; do wait "$p" || rc=1; done
    [ "$rc" = 0 ] || die "a build failed; see above"
}
