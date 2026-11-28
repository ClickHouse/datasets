# Lobbying Disclosure Act filings - every federal lobbying registration, quarterly report and
# political contribution report since 1999, from the REST API of the Senate Office of Public Records.
#
# https://lda.gov/api/v1/ (docs: https://lda.gov/api/redoc/v1/). The LDA requires the Secretary of
# the Senate "to make available to the public, in a downloadable manner to the extent technically
# practicable, all electronically filed LDA registrations and reports"; they are records of
# Congress, a work of the US Government and public domain. The API terms (https://lda.gov/api/tos/)
# ask that users cite the retrieval date and state that the "Senate Office of Public Records cannot
# vouch for the data or analyses derived from these data after the data have been retrieved from
# LDA.gov" - see the README.
#
# The API moved. lda.senate.gov was deprecated on 2026-01-09 and sunset on 2026-07-31 (it now
# answers every request with an Akamai "site under maintenance" 503); lda.gov serves the same API,
# and is now also where the House's disclosurespreview.house.gov sends people. There is no bulk
# download any more: the old quarterly XML zips on soprweb.senate.gov are gone (the host does not
# resolve) and the "Download" links on lda.gov lead back to the API. So this is an API crawl.
#
# The API pages 25 records at a time, at most, and throttles to 15 requests a minute anonymously or
# 120 a minute with a free API key (LDA_API_KEY in config.env; register at https://lda.gov/api/register/).
# 2.0 M filings and 0.68 M contribution reports are about 107,000 pages: five days anonymously,
# fifteen hours with a key. Both work; the key is strongly recommended for the first load.
#
# The unit of work is one endpoint (filings or contributions) for one month of `dt_posted`, the
# date the Senate posted the document. The API's dt_posted filters are half-open - after=D includes
# D, before=D excludes it - so months partition the record exactly; two more units catch what
# falls outside them: `early` (before 1999-01-01 - legacy rows with dates like 1905-06-24 and
# 1940-02-21) and `future` (posted after the current month, which should be empty). A month's pages
# are saved as they arrive, so an interrupted month resumes where it stopped as long as its count
# has not changed; the unit is then flattened and inserted into eight tables, and recorded in
# senate_lda_units.
#
# The tables are ReplacingMergeTree on the natural key (filing_uuid and the position of a nested
# record within it), so loading a month twice - the update re-fetches the current and previous
# month every day, and any month whose count has moved - converges to one copy. A crash between
# the inserts and the ledger row therefore costs a repeated month and nothing else. Each insert's
# query id is a function of the unit and the fetch, and drop_parts_of clears an interrupted
# attempt's parts first, so a retry does not even leave duplicates for the merges to remove.
#
# A refusing source stops the run. 429 is the throttle and is waited out (its Retry-After); 401 is
# a bad key; 403 is a block and stops at once; 5xx and network failures are retried with a growing
# pause and stop the run after LDA_MAX_TRIES consecutive failures (about an hour by default).

LDA_BASE="${LDA_BASE:-https://lda.gov/api/v1}"
LDA_UA="${LDA_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
LDA_API_KEY="${LDA_API_KEY:-}"
LDA_MAX_TRIES="${LDA_MAX_TRIES:-10}"
LDA_FIRST_MONTH="${LDA_FIRST_MONTH:-1999-01}"
# 15/minute anonymous is one request per four seconds; 120/minute is one per half a second. A
# little slower than the limit, so a clock skew between us and the throttle never trips it.
if [ -n "${LDA_REQUEST_INTERVAL:-}" ]; then :
elif [ -n "$LDA_API_KEY" ]; then LDA_REQUEST_INTERVAL=0.55
else LDA_REQUEST_INTERVAL=4.2
fi

# The flattened tables of each endpoint.
lda_tables() {
    case "$1" in
        filings) echo senate_lda_filings senate_lda_activities senate_lda_activity_lobbyists \
                      senate_lda_foreign_entities senate_lda_affiliated_organizations \
                      senate_lda_conviction_disclosures ;;
        contributions) echo senate_lda_contributions senate_lda_contribution_items ;;
        *) die "unknown endpoint $1" ;;
    esac
}

# lda_units -> "<unit>\t<query string>" for every unit, oldest first: early, every month from
# LDA_FIRST_MONTH to the current one, future.
lda_units() {
    python3 -I - "$LDA_FIRST_MONTH" <<'PY'
import datetime, sys
y, m = map(int, sys.argv[1].split("-"))
today = datetime.date.today()
print("early\tfiling_dt_posted_before=%04d-%02d-01" % (y, m))
while (y, m) <= (today.year, today.month):
    ny, nm = (y + 1, 1) if m == 12 else (y, m + 1)
    print("%04d-%02d\tfiling_dt_posted_after=%04d-%02d-01&filing_dt_posted_before=%04d-%02d-01" % (y, m, y, m, ny, nm))
    y, m = ny, nm
print("future\tfiling_dt_posted_after=%04d-%02d-01" % (y, m))
PY
}

# lda_get <url> <out> - one request, politely; 0 on success with the JSON in <out>. Dies on a block.
#
# The time of the last request is kept in a file rather than a variable: most callers run inside a
# command substitution, a subshell whose variables die with it, and a recount of 674 months asked
# through $(lda_count ...) would otherwise go out back to back.
lda_get() {
    local url="$1" out="$2" code tries=0 ra wait hdr="$2.headers" auth=() last="$WORK_DIR/last-request"
    [ -z "$LDA_API_KEY" ] || auth=(-H "Authorization: Token $LDA_API_KEY")
    while :; do
        # Pacing: at least LDA_REQUEST_INTERVAL between the starts of two requests.
        wait="$(python3 -I -c '
import sys, time
try:
    last = float(open(sys.argv[1]).read())
except (OSError, ValueError):
    last = 0.0
print(max(0.0, last + float(sys.argv[2]) - time.time()))' "$last" "$LDA_REQUEST_INTERVAL")"
        sleep "$wait"
        date +%s.%N > "$last"
        code="$(curl -sS -o "$out.part" -D "$hdr" -w '%{http_code}' --max-time 180 \
                -A "$LDA_UA" -H 'Accept: application/json' "${auth[@]}" "$url" 2>/dev/null)" || code="${code:-000}"
        case "$code" in
            200)
                if python3 -I -c 'import json, sys; d = json.load(open(sys.argv[1])); sys.exit(0 if "results" in d and "count" in d else 1)' "$out.part" 2>/dev/null; then
                    mv -f "$out.part" "$out"; rm -f "$hdr"
                    return 0
                fi
                code="200 without a result set" ;;
            429)
                ra="$(tr -d '\r' < "$hdr" | sed -n -E 's/^[Rr]etry-[Aa]fter: *([0-9]+).*/\1/p' | tail -1)"
                ra="${ra:-60}"
                # The throttle's own answer, waited out. A wait of hours means something other
                # than our pace is being limited - another client on this address, or a cut quota.
                [ "$ra" -le 7200 ] || { touch "$WORK_DIR/blocked"; die "throttled for $ra seconds; stopping"; }
                log "throttled; waiting ${ra}s as asked"
                sleep "$((ra + 1))"
                continue ;;
            401) die "the API rejected LDA_API_KEY (401)" ;;
            403) touch "$WORK_DIR/blocked"; die "the API refused the request (403): $url" ;;
            400|404) die "the API answered $code to $url: $(head -c 300 "$out.part" 2>/dev/null)" ;;
        esac
        tries=$((tries + 1))
        if [ "$tries" -ge "$LDA_MAX_TRIES" ]; then
            touch "$WORK_DIR/blocked"
            die "the API failed $tries times in a row (last: HTTP $code) on $url; stopping"
        fi
        warn "HTTP $code from $url; retrying in $((tries * 60))s ($tries of $LDA_MAX_TRIES)"
        sleep $((tries * 60))
    done
}

# lda_count <endpoint> <query> -> the number of records the API has for it (one request)
lda_count() {
    local f="$WORK_DIR/count.json"
    lda_get "$LDA_BASE/$1/?$2&page_size=1" "$f" || return 1
    python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["count"])' "$f"
}

# lda_fetch_unit <endpoint> <unit> <query> -> pages in $WORK_DIR/units/<endpoint>/<unit>/, prints
# the count the API stated. Resumes a half-fetched unit when the API's count has not changed.
lda_fetch_unit() {
    local ep="$1" unit="$2" query="$3" dir count n pages p prev last attempt
    dir="$WORK_DIR/units/$ep/$unit"
    for attempt in 1 2; do
        mkdir -p "$dir"
        lda_get "$LDA_BASE/$ep/?$query&ordering=dt_posted&page_size=25&page=1" "$dir/page.json"
        count="$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["count"])' "$dir/page.json")"
        prev="$(cat "$dir/count" 2>/dev/null || true)"
        if [ "$prev" != "$count" ]; then
            find "$dir" -name 'page-*.json' -delete
            echo "$count" > "$dir/count"
            date -u +%s > "$dir/generation"
        fi
        mv -f "$dir/page.json" "$dir/page-00001.json"
        pages=$(( (count + 24) / 25 )); [ "$pages" -ge 1 ] || pages=1
        for ((p = 2; p <= pages; p++)); do
            n="$(printf '%05d' "$p")"
            [ -s "$dir/page-$n.json" ] && continue
            lda_get "$LDA_BASE/$ep/?$query&ordering=dt_posted&page_size=25&page=$p" "$dir/page-$n.json"
            [ $((p % 200)) -ne 0 ] || log "$ep $unit: page $p of $pages"
        done
        # The count again, from the last page. A month that gained records while it was being read
        # has shifted under the pagination; read it again.
        last="$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["count"])' "$dir/page-$(printf '%05d' "$pages").json")"
        if [ "$last" = "$count" ]; then
            echo "$count"
            return 0
        fi
        warn "$ep $unit: the count moved from $count to $last while it was read; reading it again"
        rm -f "$dir/count"
    done
    die "$ep $unit: the count keeps moving"
}

# lda_flatten <endpoint> <unit dir> <out dir> <fetched_at epoch>
# Writes one TSV per table into <out dir>, named <table>.tsv, every value a string in the column
# order of lda_columns, and prints "<records> <distinct uuids>".
lda_flatten() {
    python3 -I - "$@" <<'PY'
import glob, json, os, sys

ep, src, out, fetched = sys.argv[1:5]

def s(v):
    """Every value as a string for TSV: None is empty, booleans true/false, lists as JSON."""
    if v is None:
        return ""
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (list, dict)):
        v = json.dumps(v, ensure_ascii=False)
    return (str(v).replace("\\", "\\\\").replace("\t", "\\t")
            .replace("\n", "\\n").replace("\r", "\\r"))

COLS = {
 "senate_lda_filings": "filing_uuid filing_type filing_type_display filing_year filing_period dt_posted termination_date income expenses expenses_method posted_by_name registrant_id house_registrant_id registrant_name registrant_description registrant_contact_name registrant_country registrant_ppb_country registrant_address_1 registrant_address_2 registrant_different_address registrant_city registrant_state registrant_zip client_id client_registrant_client_id client_name client_general_description client_government_entity client_self_select client_state client_country client_ppb_state client_ppb_country client_effective_date issue_codes lobbyist_ids activity_count foreign_entity_count affiliated_organization_count conviction_disclosure_count filing_document_url filing_document_content_type fetched_at",
 "senate_lda_activities": "filing_uuid activity_index filing_year filing_period filing_type registrant_id client_id general_issue_code description foreign_entity_issues government_entities lobbyist_ids fetched_at",
 "senate_lda_activity_lobbyists": "lobbyist_id filing_uuid activity_index lobbyist_index filing_year filing_period registrant_id client_id general_issue_code prefix first_name nickname middle_name last_name suffix covered_position new fetched_at",
 "senate_lda_foreign_entities": "filing_uuid entity_index filing_year registrant_id client_id name contribution ownership_percentage address city state country ppb_city ppb_state ppb_country fetched_at",
 "senate_lda_affiliated_organizations": "filing_uuid organization_index filing_year registrant_id client_id name url address city state zip country ppb_city ppb_state ppb_country fetched_at",
 "senate_lda_conviction_disclosures": "filing_uuid disclosure_index filing_year registrant_id client_id lobbyist_id first_name middle_name last_name date description fetched_at",
 "senate_lda_contributions": "filing_uuid filing_type filing_year filing_period filer_type dt_posted registrant_id house_registrant_id registrant_name lobbyist_id lobbyist_prefix lobbyist_first_name lobbyist_nickname lobbyist_middle_name lobbyist_last_name lobbyist_suffix contact_name comments address_1 address_2 city state zip country no_contributions pacs item_count filing_document_url fetched_at",
 "senate_lda_contribution_items": "filing_uuid item_index filing_year filing_period registrant_id lobbyist_id contribution_type contributor_name payee_name honoree_name amount date fetched_at",
}
if os.environ.get("LDA_PRINT_COLUMNS"):
    print(COLS[os.environ["LDA_PRINT_COLUMNS"]])
    sys.exit(0)

tables = [t for t in COLS if (t.startswith("senate_lda_contribution") == (ep == "contributions"))]
files = {t: open(os.path.join(out, t + ".tsv"), "w", encoding="utf-8") for t in tables}
counts = {t: 0 for t in tables}

def emit(t, row):
    cols = COLS[t].split()
    if set(row) != set(cols):
        sys.exit("%s: row keys differ from the columns: %s" % (t, sorted(set(row) ^ set(cols))))
    files[t].write("\t".join(s(row[c]) for c in cols) + "\n")
    counts[t] += 1

def addr(o, *keys):
    return ", ".join(o[k] for k in keys if o.get(k))

records, uuids = 0, set()
pages = sorted(glob.glob(os.path.join(src, "page-*.json")))
if not pages:
    sys.exit("no pages in " + src)
for page in pages:
    for r in json.load(open(page, encoding="utf-8"))["results"]:
        records += 1
        uuids.add(r["filing_uuid"])
        reg = r["registrant"] or {}
        base = dict(filing_uuid=r["filing_uuid"], filing_year=r["filing_year"], fetched_at=fetched)
        if ep == "filings":
            cl = r["client"] or {}
            acts = r["lobbying_activities"] or []
            ids = dict(registrant_id=reg.get("id"), client_id=cl.get("id"))
            emit("senate_lda_filings", dict(base, **ids,
                filing_type=r["filing_type"], filing_type_display=r["filing_type_display"],
                filing_period=r["filing_period"], dt_posted=r["dt_posted"],
                termination_date=r["termination_date"], income=r["income"], expenses=r["expenses"],
                expenses_method=r["expenses_method"], posted_by_name=r["posted_by_name"],
                house_registrant_id=reg.get("house_registrant_id"), registrant_name=reg.get("name"),
                registrant_description=reg.get("description"), registrant_contact_name=reg.get("contact_name"),
                registrant_country=r["registrant_country"], registrant_ppb_country=r["registrant_ppb_country"],
                registrant_address_1=r["registrant_address_1"], registrant_address_2=r["registrant_address_2"],
                registrant_different_address=r["registrant_different_address"],
                registrant_city=r["registrant_city"], registrant_state=r["registrant_state"],
                registrant_zip=r["registrant_zip"],
                client_registrant_client_id=cl.get("client_id"), client_name=cl.get("name"),
                client_general_description=cl.get("general_description"),
                client_government_entity=cl.get("client_government_entity"),
                client_self_select=cl.get("client_self_select"), client_state=cl.get("state"),
                client_country=cl.get("country"), client_ppb_state=cl.get("ppb_state"),
                client_ppb_country=cl.get("ppb_country"), client_effective_date=cl.get("effective_date"),
                issue_codes=[a["general_issue_code"] for a in acts],
                lobbyist_ids=sorted({l["lobbyist"]["id"] for a in acts for l in (a["lobbyists"] or []) if l.get("lobbyist")}),
                activity_count=len(acts), foreign_entity_count=len(r["foreign_entities"] or []),
                affiliated_organization_count=len(r["affiliated_organizations"] or []),
                conviction_disclosure_count=len(r["conviction_disclosures"] or []),
                filing_document_url=r["filing_document_url"],
                filing_document_content_type=r["filing_document_content_type"]))
            for i, a in enumerate(acts):
                lobs = a["lobbyists"] or []
                emit("senate_lda_activities", dict(base, **ids, activity_index=i,
                    filing_period=r["filing_period"], filing_type=r["filing_type"],
                    general_issue_code=a["general_issue_code"], description=a["description"],
                    foreign_entity_issues=a["foreign_entity_issues"],
                    government_entities=[g["name"] for g in (a["government_entities"] or [])],
                    lobbyist_ids=[l["lobbyist"]["id"] for l in lobs if l.get("lobbyist")]))
                for j, l in enumerate(lobs):
                    p = l.get("lobbyist") or {}
                    emit("senate_lda_activity_lobbyists", dict(base, **ids, lobbyist_id=p.get("id"),
                        activity_index=i, lobbyist_index=j, filing_period=r["filing_period"],
                        general_issue_code=a["general_issue_code"], prefix=p.get("prefix_display"),
                        first_name=p.get("first_name"), nickname=p.get("nickname"),
                        middle_name=p.get("middle_name"), last_name=p.get("last_name"),
                        suffix=p.get("suffix_display"), covered_position=l.get("covered_position"),
                        new=l.get("new")))
            for i, e in enumerate(r["foreign_entities"] or []):
                emit("senate_lda_foreign_entities", dict(base, **ids, entity_index=i, name=e["name"],
                    contribution=e["contribution"], ownership_percentage=e["ownership_percentage"],
                    address=e["address"], city=e["city"], state=e["state"], country=e["country"],
                    ppb_city=e["ppb_city"], ppb_state=e["ppb_state"], ppb_country=e["ppb_country"]))
            for i, o in enumerate(r["affiliated_organizations"] or []):
                emit("senate_lda_affiliated_organizations", dict(base, **ids, organization_index=i,
                    name=o["name"], url=o["url"],
                    address=addr(o, "address_1", "address_2", "address_3", "address_4"),
                    city=o["city"], state=o["state"], zip=o["zip"], country=o["country"],
                    ppb_city=o["ppb_city"], ppb_state=o["ppb_state"], ppb_country=o["ppb_country"]))
            for i, c in enumerate(r["conviction_disclosures"] or []):
                p = c.get("lobbyist") or {}
                emit("senate_lda_conviction_disclosures", dict(base, **ids, disclosure_index=i,
                    lobbyist_id=p.get("id"), first_name=p.get("first_name"),
                    middle_name=p.get("middle_name"), last_name=p.get("last_name"),
                    date=c["date"], description=c["description"]))
        else:
            lob = r["lobbyist"] or {}
            items = r["contribution_items"] or []
            emit("senate_lda_contributions", dict(base,
                filing_type=r["filing_type"], filing_period=r["filing_period"],
                filer_type=r["filer_type"], dt_posted=r["dt_posted"], registrant_id=reg.get("id"),
                house_registrant_id=reg.get("house_registrant_id"), registrant_name=reg.get("name"),
                lobbyist_id=lob.get("id"), lobbyist_prefix=lob.get("prefix_display"),
                lobbyist_first_name=lob.get("first_name"), lobbyist_nickname=lob.get("nickname"),
                lobbyist_middle_name=lob.get("middle_name"), lobbyist_last_name=lob.get("last_name"),
                lobbyist_suffix=lob.get("suffix_display"), contact_name=r["contact_name"],
                comments=r["comments"], address_1=r["address_1"], address_2=r["address_2"],
                city=r["city"], state=r["state"], zip=r["zip"], country=r["country"],
                no_contributions=r["no_contributions"], pacs=r["pacs"] or [], item_count=len(items),
                filing_document_url=r["filing_document_url"]))
            for i, it in enumerate(items):
                emit("senate_lda_contribution_items", dict(base, item_index=i,
                    filing_period=r["filing_period"], registrant_id=reg.get("id"),
                    lobbyist_id=lob.get("id"), contribution_type=it["contribution_type"],
                    contributor_name=it["contributor_name"], payee_name=it["payee_name"],
                    honoree_name=it["honoree_name"], amount=it["amount"], date=it["date"]))
for f in files.values():
    f.close()
with open(os.path.join(out, "counts.tsv"), "w") as f:
    for t in tables:
        f.write("%s\t%d\n" % (t, counts[t]))
print(records, len(uuids))
PY
}

# lda_columns <table> -> its TSV column names, from the flattener (the one place they are listed)
lda_columns() { LDA_PRINT_COLUMNS="$1" lda_flatten x x x x; }

# Conversions shared by the SELECTs. Timestamps carry their offset ("2024-03-01T09:43:55-05:00")
# and some are absurd (1905-06-24), so DateTime64 rather than DateTime, which stops at 1970.
lda_ts()   { printf "parseDateTime64BestEffort(%s, 0, 'UTC')" "$1"; }
lda_date() { printf "if(%s = '', NULL, toDate32(%s))" "$1" "$1"; }
lda_bool() { printf "if(%s = '', NULL, %s = 'true')" "$1" "$1"; }
lda_dec()  { printf "toDecimal64OrNull(%s, 2)" "$1"; }
lda_u32()  { printf "toUInt32OrZero(%s)" "$1"; }

# lda_select <table> <tsv> -> the SELECT for clickhouse-local
lda_select() {
    local t="$1" tsv="$2" struct
    struct="$(lda_columns "$t" | tr ' ' '\n' | sed 's/.*/& String/' | paste -sd, -)"
    local from="FROM file('$tsv', TSV, '$struct')"
    case "$t" in
        senate_lda_filings) cat <<SQL
SELECT toUUID(filing_uuid) AS filing_uuid, filing_type, filing_type_display,
    toUInt16(filing_year) AS filing_year, filing_period, $(lda_ts dt_posted) AS dt_posted,
    $(lda_date termination_date) AS termination_date, $(lda_dec income) AS income,
    $(lda_dec expenses) AS expenses, expenses_method, posted_by_name,
    $(lda_u32 registrant_id) AS registrant_id, toUInt32OrNull(house_registrant_id) AS house_registrant_id,
    registrant_name, registrant_description, registrant_contact_name, registrant_country,
    registrant_ppb_country, registrant_address_1, registrant_address_2,
    $(lda_bool registrant_different_address) AS registrant_different_address,
    registrant_city, registrant_state, registrant_zip,
    $(lda_u32 client_id) AS client_id, client_registrant_client_id, client_name,
    client_general_description, $(lda_bool client_government_entity) AS client_government_entity,
    $(lda_bool client_self_select) AS client_self_select, client_state, client_country,
    client_ppb_state, client_ppb_country, $(lda_date client_effective_date) AS client_effective_date,
    JSONExtract(issue_codes, 'Array(String)') AS issue_codes,
    JSONExtract(lobbyist_ids, 'Array(UInt32)') AS lobbyist_ids,
    toUInt16(activity_count) AS activity_count, toUInt16(foreign_entity_count) AS foreign_entity_count,
    toUInt16(affiliated_organization_count) AS affiliated_organization_count,
    toUInt16(conviction_disclosure_count) AS conviction_disclosure_count,
    filing_document_url, filing_document_content_type,
    toDateTime(toUInt32(fetched_at)) AS fetched_at
$from
SQL
        ;;
        senate_lda_activities) cat <<SQL
SELECT toUUID(filing_uuid) AS filing_uuid, toUInt16(activity_index) AS activity_index,
    toUInt16(filing_year) AS filing_year, filing_period, filing_type,
    $(lda_u32 registrant_id) AS registrant_id, $(lda_u32 client_id) AS client_id,
    general_issue_code, description, foreign_entity_issues,
    JSONExtract(government_entities, 'Array(String)') AS government_entities,
    JSONExtract(lobbyist_ids, 'Array(UInt32)') AS lobbyist_ids,
    toDateTime(toUInt32(fetched_at)) AS fetched_at
$from
SQL
        ;;
        senate_lda_activity_lobbyists) cat <<SQL
SELECT $(lda_u32 lobbyist_id) AS lobbyist_id, toUUID(filing_uuid) AS filing_uuid,
    toUInt16(activity_index) AS activity_index, toUInt16(lobbyist_index) AS lobbyist_index,
    toUInt16(filing_year) AS filing_year, filing_period,
    $(lda_u32 registrant_id) AS registrant_id, $(lda_u32 client_id) AS client_id,
    general_issue_code, prefix, first_name, nickname, middle_name, last_name, suffix,
    covered_position, $(lda_bool new) AS new, toDateTime(toUInt32(fetched_at)) AS fetched_at
$from
SQL
        ;;
        senate_lda_foreign_entities) cat <<SQL
SELECT toUUID(filing_uuid) AS filing_uuid, toUInt16(entity_index) AS entity_index,
    toUInt16(filing_year) AS filing_year, $(lda_u32 registrant_id) AS registrant_id,
    $(lda_u32 client_id) AS client_id, name, $(lda_dec contribution) AS contribution,
    $(lda_dec ownership_percentage) AS ownership_percentage, address, city, state, country,
    ppb_city, ppb_state, ppb_country, toDateTime(toUInt32(fetched_at)) AS fetched_at
$from
SQL
        ;;
        senate_lda_affiliated_organizations) cat <<SQL
SELECT toUUID(filing_uuid) AS filing_uuid, toUInt16(organization_index) AS organization_index,
    toUInt16(filing_year) AS filing_year, $(lda_u32 registrant_id) AS registrant_id,
    $(lda_u32 client_id) AS client_id, name, url, address, city, state, zip, country,
    ppb_city, ppb_state, ppb_country, toDateTime(toUInt32(fetched_at)) AS fetched_at
$from
SQL
        ;;
        senate_lda_conviction_disclosures) cat <<SQL
SELECT toUUID(filing_uuid) AS filing_uuid, toUInt16(disclosure_index) AS disclosure_index,
    toUInt16(filing_year) AS filing_year, $(lda_u32 registrant_id) AS registrant_id,
    $(lda_u32 client_id) AS client_id, $(lda_u32 lobbyist_id) AS lobbyist_id,
    first_name, middle_name, last_name, $(lda_date date) AS date, description,
    toDateTime(toUInt32(fetched_at)) AS fetched_at
$from
SQL
        ;;
        senate_lda_contributions) cat <<SQL
SELECT toUUID(filing_uuid) AS filing_uuid, filing_type, toUInt16(filing_year) AS filing_year,
    filing_period, filer_type, $(lda_ts dt_posted) AS dt_posted,
    $(lda_u32 registrant_id) AS registrant_id, toUInt32OrNull(house_registrant_id) AS house_registrant_id,
    registrant_name, $(lda_u32 lobbyist_id) AS lobbyist_id, lobbyist_prefix, lobbyist_first_name,
    lobbyist_nickname, lobbyist_middle_name, lobbyist_last_name, lobbyist_suffix,
    contact_name, comments, address_1, address_2, city, state, zip, country,
    $(lda_bool no_contributions) AS no_contributions, JSONExtract(pacs, 'Array(String)') AS pacs,
    toUInt32(item_count) AS item_count, filing_document_url,
    toDateTime(toUInt32(fetched_at)) AS fetched_at
$from
SQL
        ;;
        senate_lda_contribution_items) cat <<SQL
SELECT toUUID(filing_uuid) AS filing_uuid, toUInt32(item_index) AS item_index,
    toUInt16(filing_year) AS filing_year, filing_period, $(lda_u32 registrant_id) AS registrant_id,
    $(lda_u32 lobbyist_id) AS lobbyist_id, contribution_type, contributor_name, payee_name,
    honoree_name, $(lda_dec amount) AS amount, $(lda_date date) AS date,
    toDateTime(toUInt32(fetched_at)) AS fetched_at
$from
SQL
        ;;
        *) die "no SELECT for $t" ;;
    esac
}

# lda_load_unit <endpoint> <unit> <query> - fetch, flatten, insert, record
lda_load_unit() {
    local ep="$1" unit="$2" query="$3" count dir out gen recs uuids t qid rows want summary=""
    [ ! -e "$WORK_DIR/blocked" ] || die "the API refused us earlier in this run"
    count="$(lda_fetch_unit "$ep" "$unit" "$query")" || die "$ep $unit: the fetch failed"
    dir="$WORK_DIR/units/$ep/$unit"
    gen="$(cat "$dir/generation")"
    out="$WORK_DIR/flat/$ep/$unit"
    rm -rf "$out"; mkdir -p "$out"
    read -r recs uuids < <(lda_flatten "$ep" "$dir" "$out" "$gen") || die "$ep $unit: could not flatten"
    [ "$recs" = "$count" ] || die "$ep $unit: the API stated $count records and the pages hold $recs"
    [ "$uuids" = "$count" ] || die "$ep $unit: $count records but $uuids distinct filings; the pagination repeated or skipped some"
    for t in $(lda_tables "$ep"); do
        want="$(awk -F'\t' -v t="$t" '$1 == t {print $2}' "$out/counts.tsv")"
        [ "${want:-0}" -gt 0 ] || continue
        # A function of the unit and the fetch: an interrupted attempt at this same fetch is cleared
        # before the retry, and a later fetch of the month is a different id (the Replacing engine
        # removes the overlap with the earlier one).
        qid="lda-$t-$ep-$unit-$gen"
        drop_parts_of "$t" "$qid"
        if ! INSERT_QUERY_ID="$qid" ch_insert_local "$t" "$(lda_select "$t" "$out/$t.tsv")"; then
            drop_parts_of "$t" "$qid"
            die "$ep $unit: the insert into $t failed"
        fi
        rows="$(inserted_rows "$qid")"
        if [ "$rows" != "$want" ]; then
            drop_parts_of "$t" "$qid"
            die "$ep $unit: flattened $want rows for $t and the insert wrote $rows"
        fi
        summary="$summary $t=$rows"
    done
    ch_query "INSERT INTO \`$DB\`.senate_lda_units (endpoint, unit, query, api_count, records, fetched_at, loaded_at)
              VALUES ('$ep', '$unit', '$query', $count, $recs, toDateTime($gen), now())" >/dev/null
    rm -rf "$out" "$dir"
    log "$ep $unit: $count records,$summary"
}

# lda_loaded -> "<endpoint>\t<unit>\t<api_count>" for every unit in the ledger
lda_loaded() {
    ch_query "SELECT endpoint, unit, argMax(api_count, loaded_at) FROM \`$DB\`.senate_lda_units
              GROUP BY endpoint, unit ORDER BY endpoint, unit"
}

# lda_run <mode> - mode: populate (every unit not yet loaded), update (that, plus the current and
# previous month and future, plus - weekly - every month whose count has moved since it was loaded)
lda_run() {
    local mode="$1" ep unit query loaded todo=0 cur prev recount=0 n last_recount
    rm -f "$WORK_DIR/blocked"
    loaded="$WORK_DIR/loaded.tsv"
    lda_loaded > "$loaded" || die "could not read senate_lda_units"
    lda_units > "$WORK_DIR/units.tsv"
    [ "$(wc -l < "$WORK_DIR/units.tsv")" -ge 300 ] || die "the unit list is short: $(wc -l < "$WORK_DIR/units.tsv")"
    cur="$(date -u +%Y-%m)"; prev="$(date -u -d "$(date -u +%Y-%m-01) -1 day" +%Y-%m)"
    if [ "$mode" = update ]; then
        last_recount="$(cat "$STATE_DIR/last-recount" 2>/dev/null || echo 0)"
        [ $(( $(date -u +%s) - last_recount )) -lt $((7 * 86400)) ] || recount=1
    fi
    [ "${LDA_RECOUNT:-0}" != 1 ] || recount=1
    for ep in ${LDA_ENDPOINTS:-filings contributions}; do
        while IFS=$'\t' read -r unit query; do
            [ -z "${LDA_ONLY_UNIT:-}" ] || [ "$unit" = "$LDA_ONLY_UNIT" ] || continue
            local have
            have="$(awk -F'\t' -v e="$ep" -v u="$unit" '$1 == e && $2 == u {print $3}' "$loaded")"
            if [ -z "$have" ]; then
                :
            elif [ "$mode" = update ] && { [ "$unit" = "$cur" ] || [ "$unit" = "$prev" ] || [ "$unit" = future ]; }; then
                :
            elif [ "$recount" = 1 ]; then
                n="$(lda_count "$ep" "$query")" || die "$ep $unit: could not count it"
                [ "$n" != "$have" ] || continue
                log "$ep $unit: the API now has $n records, $have were loaded"
            else
                continue
            fi
            lda_load_unit "$ep" "$unit" "$query"
            todo=$((todo + 1))
        done < "$WORK_DIR/units.tsv"
    done
    [ "$recount" = 0 ] || date -u +%s > "$STATE_DIR/last-recount"
    log "$todo unit(s) loaded"
}
