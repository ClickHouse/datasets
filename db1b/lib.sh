# DB1B - the US DOT Airline Origin and Destination Survey, a 10% sample of airline tickets.
#
# https://www.transtats.bts.gov/DatabaseInfo.asp?QO_VQ=EFI  -  public domain (US government work).
#
# The survey has three tables - Ticket, Market, Coupon - and BTS serves them two ways.
#
# PREZIP, one zip per table and quarter:
#
#   https://www.transtats.bts.gov/PREZIP/Origin_and_Destination_Survey_DB1B<Kind>_<year>_<quarter>.zip
#
# Measured 2026-11-27 by HEAD on every quarter: Ticket and Market from 2000 Q1, Coupon from 2001
# Q1, all three through 2025 Q2, with no hole in between - 302 files, 28.4 GB compressed. Each
# holds one CSV whose lines all end in a trailing comma (an empty last field) and whose integer
# counts are written as decimals (`1.00` passengers, `2375.00` miles). Same header in every era
# sampled.
#
# The field-selection form (DL_SelectFields.aspx), which reaches back to the survey's start in
# 1993 Q1. It is an ASP.NET postback: ticking "Prezipped File" only redirects to the PREZIP name
# above (a 404 before 2000), so the form is posted with every column ticked and that option off,
# and BTS builds the zip on request - 1 min 50 s and 17 MB for the tickets of 1993 Q1. That CSV
# has the same columns in the same order under different names (ITIN_ID, not "ItinID"), no
# quotes, no trailing comma, and CRLF line ends. db1b/form.py does the posting. The form is used
# only for the quarters PREZIP does not have: 1993-1999, and the coupons of 2000.
#
# Either way the CSV is read positionally, every field a String, and converted explicitly; the
# header is compared to the exact one expected for that source before a byte is loaded, because
# CSVWithNames would match by name and fill a renamed column with defaults in silence
# (clickhouse-loader-traps).
#
# The unit of work is one table-quarter. A unit is loaded by streaming `unzip -p` through
# clickhouse-local into the writer under a query id that is a pure function of the unit, and is
# recorded in db1b_quarters only after the table's own count for that quarter has been checked
# against the rows inserted and the data lines in the file. Before a unit is loaded, anything the
# table already holds for that quarter - left by a run that died before its ledger row - is
# removed: first by dropping the parts of the earlier attempt by query id, then, if anything is
# left because those parts had merged, by a synchronous delete, which the sort key (year,
# quarter, ...) keeps to that quarter's granules.

DB1B_BASE="${DB1B_BASE:-https://www.transtats.bts.gov/PREZIP}"
DB1B_FORM="${DB1B_FORM:-https://www.transtats.bts.gov/DL_SelectFields.aspx}"
DB1B_FROM="${DB1B_FROM:-1993}"
DB1B_KINDS="${DB1B_KINDS:-Ticket Market Coupon}"

# Column maps: <PREZIP header>|<column>|<conversion>|<form header>, in file order. Conversions:
#   s  String as is           u8..u32  unsigned integer, written as a decimal ("1.00")
#   u64  identifier, written as an integer
#   b  0/1 flag ("0.00")      d2 / d4  exact decimal with 2 / 4 places
DB1B_TICKET_COLS="
ItinID|itin_id|u64|ITIN_ID
Coupons|coupons|u8|COUPONS
Year|year|u16|YEAR
Quarter|quarter|u8|QUARTER
Origin|origin|s|ORIGIN
OriginAirportID|origin_airport_id|u32|ORIGIN_AIRPORT_ID
OriginAirportSeqID|origin_airport_seq_id|u32|ORIGIN_AIRPORT_SEQ_ID
OriginCityMarketID|origin_city_market_id|u32|ORIGIN_CITY_MARKET_ID
OriginCountry|origin_country|s|ORIGIN_COUNTRY
OriginStateFips|origin_state_fips|s|ORIGIN_STATE_FIPS
OriginState|origin_state|s|ORIGIN_STATE_ABR
OriginStateName|origin_state_name|s|ORIGIN_STATE_NM
OriginWac|origin_wac|u16|ORIGIN_WAC
RoundTrip|round_trip|b|ROUNDTRIP
OnLine|online|b|ONLINE
DollarCred|dollar_cred|b|DOLLAR_CRED
FarePerMile|fare_per_mile|d4|ITIN_YIELD
RPCarrier|rp_carrier|s|REPORTING_CARRIER
Passengers|passengers|u32|PASSENGERS
ItinFare|itin_fare|d2|ITIN_FARE
BulkFare|bulk_fare|b|BULK_FARE
Distance|distance|u32|DISTANCE
DistanceGroup|distance_group|u8|DISTANCE_GROUP
MilesFlown|miles_flown|u32|MILES_FLOWN
ItinGeoType|itin_geo_type|u8|ITIN_GEO_TYPE"

DB1B_MARKET_COLS="
ItinID|itin_id|u64|ITIN_ID
MktID|mkt_id|u64|MKT_ID
MktCoupons|mkt_coupons|u8|MARKET_COUPONS
Year|year|u16|YEAR
Quarter|quarter|u8|QUARTER
OriginAirportID|origin_airport_id|u32|ORIGIN_AIRPORT_ID
OriginAirportSeqID|origin_airport_seq_id|u32|ORIGIN_AIRPORT_SEQ_ID
OriginCityMarketID|origin_city_market_id|u32|ORIGIN_CITY_MARKET_ID
Origin|origin|s|ORIGIN
OriginCountry|origin_country|s|ORIGIN_COUNTRY
OriginStateFips|origin_state_fips|s|ORIGIN_STATE_FIPS
OriginState|origin_state|s|ORIGIN_STATE_ABR
OriginStateName|origin_state_name|s|ORIGIN_STATE_NM
OriginWac|origin_wac|u16|ORIGIN_WAC
DestAirportID|dest_airport_id|u32|DEST_AIRPORT_ID
DestAirportSeqID|dest_airport_seq_id|u32|DEST_AIRPORT_SEQ_ID
DestCityMarketID|dest_city_market_id|u32|DEST_CITY_MARKET_ID
Dest|dest|s|DEST
DestCountry|dest_country|s|DEST_COUNTRY
DestStateFips|dest_state_fips|s|DEST_STATE_FIPS
DestState|dest_state|s|DEST_STATE_ABR
DestStateName|dest_state_name|s|DEST_STATE_NM
DestWac|dest_wac|u16|DEST_WAC
AirportGroup|airport_group|s|AIRPORT_GROUP
WacGroup|wac_group|s|WAC_GROUP
TkCarrierChange|tk_carrier_change|b|TK_CARRIER_CHANGE
TkCarrierGroup|tk_carrier_group|s|TK_CARRIER_GROUP
OpCarrierChange|op_carrier_change|b|OP_CARRIER_CHANGE
OpCarrierGroup|op_carrier_group|s|OP_CARRIER_GROUP
RPCarrier|rp_carrier|s|REPORTING_CARRIER
TkCarrier|tk_carrier|s|TICKET_CARRIER
OpCarrier|op_carrier|s|OPERATING_CARRIER
BulkFare|bulk_fare|b|BULK_FARE
Passengers|passengers|u32|PASSENGERS
MktFare|mkt_fare|d2|MARKET_FARE
MktDistance|mkt_distance|u32|MARKET_DISTANCE
MktDistanceGroup|mkt_distance_group|u8|DISTANCE_GROUP
MktMilesFlown|mkt_miles_flown|u32|MARKET_MILES_FLOWN
NonStopMiles|nonstop_miles|u32|NONSTOP_MILES
ItinGeoType|itin_geo_type|u8|ITIN_GEO_TYPE
MktGeoType|mkt_geo_type|u8|MKT_GEO_TYPE"

DB1B_COUPON_COLS="
ItinID|itin_id|u64|ITIN_ID
MktID|mkt_id|u64|MKT_ID
SeqNum|seq_num|u8|SEQ_NUM
Coupons|coupons|u8|COUPONS
Year|year|u16|YEAR
OriginAirportID|origin_airport_id|u32|ORIGIN_AIRPORT_ID
OriginAirportSeqID|origin_airport_seq_id|u32|ORIGIN_AIRPORT_SEQ_ID
OriginCityMarketID|origin_city_market_id|u32|ORIGIN_CITY_MARKET_ID
Quarter|quarter|u8|QUARTER
Origin|origin|s|ORIGIN
OriginCountry|origin_country|s|ORIGIN_COUNTRY
OriginStateFips|origin_state_fips|s|ORIGIN_STATE_FIPS
OriginState|origin_state|s|ORIGIN_STATE_ABR
OriginStateName|origin_state_name|s|ORIGIN_STATE_NM
OriginWac|origin_wac|u16|ORIGIN_WAC
DestAirportID|dest_airport_id|u32|DEST_AIRPORT_ID
DestAirportSeqID|dest_airport_seq_id|u32|DEST_AIRPORT_SEQ_ID
DestCityMarketID|dest_city_market_id|u32|DEST_CITY_MARKET_ID
Dest|dest|s|DEST
DestCountry|dest_country|s|DEST_COUNTRY
DestStateFips|dest_state_fips|s|DEST_STATE_FIPS
DestState|dest_state|s|DEST_STATE_ABR
DestStateName|dest_state_name|s|DEST_STATE_NM
DestWac|dest_wac|u16|DEST_WAC
Break|trip_break|s|TRIP_BREAK
CouponType|coupon_type|s|COUPON_TYPE
TkCarrier|tk_carrier|s|TICKET_CARRIER
OpCarrier|op_carrier|s|OPERATING_CARRIER
RPCarrier|rp_carrier|s|REPORTING_CARRIER
Passengers|passengers|u32|PASSENGERS
FareClass|fare_class|s|FARE_CLASS
Distance|distance|u32|DISTANCE
DistanceGroup|distance_group|u8|DISTANCE_GROUP
Gateway|gateway|b|GATEWAY
ItinGeoType|itin_geo_type|u8|ITIN_GEO_TYPE
CouponGeoType|coupon_geo_type|u8|COUPON_GEO_TYPE"


# db1b_table <Kind> -> the table it loads into
db1b_table() {
    case "$1" in
        Ticket) echo db1b_tickets ;; Market) echo db1b_markets ;; Coupon) echo db1b_coupons ;;
        *) die "unknown DB1B table kind: $1" ;;
    esac
}

# db1b_form_id <Kind> -> the form's table selector (gnoyr_VQ), as linked from the database page
db1b_form_id() {
    case "$1" in
        Ticket) echo FKF ;; Market) echo FHK ;; Coupon) echo FLM ;;
        *) die "unknown DB1B table kind: $1" ;;
    esac
}

db1b_cols() {
    case "$1" in
        Ticket) printf '%s\n' "$DB1B_TICKET_COLS" ;; Market) printf '%s\n' "$DB1B_MARKET_COLS" ;;
        Coupon) printf '%s\n' "$DB1B_COUPON_COLS" ;; *) die "unknown DB1B table kind: $1" ;;
    esac | sed '/^$/d'
}

# db1b_source <Kind> <year> -> prezip or form
# PREZIP starts at 2000 for Ticket and Market and at 2001 for Coupon; before that only the form.
db1b_source() {
    local first=2000
    [ "$1" = Coupon ] && first=2001
    if [ "$2" -ge "$first" ]; then echo prezip; else echo form; fi
}

db1b_file() { echo "Origin_and_Destination_Survey_DB1B$1_$2_$3.zip"; }
db1b_url()  { echo "$DB1B_BASE/$(db1b_file "$@")"; }

# db1b_header <Kind> <source> -> the exact first line the CSV must have
db1b_header() {
    if [ "$2" = form ]; then
        db1b_cols "$1" | cut -d'|' -f4 | paste -sd,
    else
        db1b_cols "$1" | cut -d'|' -f1 | sed 's/.*/"&"/' | tr '\n' ','; echo
    fi
}

# db1b_structure <Kind> <source> -> c1 String, ..., cN String[, c_extra String]
# The PREZIP trailing comma is a real (empty) field and is caught as c_extra.
db1b_structure() {
    local n i s=""
    n="$(db1b_cols "$1" | wc -l)"
    for i in $(seq 1 "$n"); do s+="c$i String, "; done
    if [ "$2" = form ]; then printf '%s' "${s%, }"; else printf '%sc_extra String' "$s"; fi
}

# db1b_select <Kind> <source> -> the clickhouse-local SELECT over the positional `table`
# Conversions are strict on purpose: a value that does not parse fails the unit rather than
# becoming a zero. The output aliases are the table's column names, which is what makes a
# Native insert land them (it matches by name).
db1b_select() {
    local i=0 name col conv form expr sel="" where="1"
    while IFS='|' read -r name col conv form; do
        i=$((i + 1))
        case "$conv" in
            s)   expr="c$i" ;;
            # Identifiers are written as integers and exceed what a Float64 holds exactly in
            # principle, so they are parsed directly; counts are written "1.00".
            u64) expr="toUInt64(c$i)" ;;
            u8|u16|u32) expr="to${conv/u/UInt}(toFloat64(c$i))" ;;
            b)   expr="CAST(toFloat64(c$i) != 0 AS Bool)" ;;
            # Decimal64: a 2018 Q4 ticket is $12,977,000, past what Decimal(9, 2) holds.
            d2)  expr="toDecimal64(c$i, 2)" ;;
            d4)  expr="toDecimal64(c$i, 4)" ;;
            *)   die "unknown conversion $conv for $name" ;;
        esac
        sel+="    $expr AS $col,"$'\n'
    done < <(db1b_cols "$1")
    # A non-empty trailing field would mean the line has one column too many: dropping it here
    # makes the row count disagree with the file, which fails the unit.
    [ "$2" = form ] || where="c_extra = ''"
    printf 'SELECT\n%s\nFROM table\nWHERE %s' "${sel%,$'\n'}" "$where"
}

# db1b_head <url> -> "<status> <content-length> <last-modified epoch>" (status 000 if unreachable)
# BTS answers a quarter it has not published with a 404 and a 108 KB HTML page. Anything other
# than 200 or 404 is the server refusing or failing, which the callers treat as a reason to stop.
db1b_head() {
    local h code len lm
    h="$(curl -skI --max-time 60 --retry 3 --retry-delay 10 "$1" 2>/dev/null | tr -d '\r')" || true
    code="$(awk '/^HTTP/{c=$2} END{print c+0}' <<<"$h")"
    len="$(awk 'tolower($1)=="content-length:"{l=$2} END{print l+0}' <<<"$h")"
    lm="$(sed -n 's/^[Ll]ast-[Mm]odified: *//p' <<<"$h" | tail -1)"
    lm="$( [ -n "$lm" ] && date -u -d "$lm" +%s 2>/dev/null || echo 0)"
    printf '%03d %s %s\n' "$code" "$len" "$lm"
}

# db1b_download <url> <dest dir> <expected bytes> -> path of the complete file
# `wget -P` writes the URL's basename and resumes byte-identically, which `-O` cannot
# (clickhouse-loader-traps), and the size is checked against what BTS stated, not trusted.
db1b_download() {
    local url="$1" dir="$2" want="$3" f try
    f="$dir/$(basename "$url")"
    mkdir -p "$dir"
    for try in 1 2 3 4 5 6; do
        [ -f "$f" ] && [ "$(stat -c %s "$f")" = "$want" ] && { echo "$f"; return 0; }
        [ -f "$f" ] && [ "$(stat -c %s "$f")" -gt "$want" ] && rm -f "$f"
        wget -q --no-check-certificate --continue --tries=5 --timeout=120 -P "$dir" "$url" || sleep $((try * 30))
    done
    [ -f "$f" ] && [ "$(stat -c %s "$f")" = "$want" ] && { echo "$f"; return 0; }
    warn "$(basename "$url"): could not download all $want bytes (have $( [ -f "$f" ] && stat -c %s "$f" || echo 0))"
    return 1
}

# db1b_form_url <Kind> -> the form page for that table; both query parameters are needed
db1b_form_url() {
    echo "$DB1B_FORM?gnoyr_VQ=$(db1b_form_id "$1")&QO_fu146_anzr=b4vtv0%20n0q%20Qr56v0n6v10%20f748rB"
}

# db1b_form_download <Kind> <year> <quarter> <dest dir> -> path of one CSV holding the quarter
#
# Asked for a whole quarter at once, BTS builds the file while the request waits and resets the
# connection at about five minutes: the tickets of 1993 Q1 came back in 1 min 50 s, the markets in
# five, and the coupons twice not at all. So the quarter is asked for one geography at a time - the
# form's 54 states and territories, 5 to 50 seconds each, six minutes for a quarter of tickets and
# about half an hour for one of coupons - and put back together here.
#
# For tickets the geography is the origin state, a partition: the 54 pieces of 1993 Q1 put back
# together are byte for byte the size of the whole export, 1,490,952 rows either way. For coupons
# it is not: a row is selected when EITHER end of the segment is in the state (Rhode Island, 1993
# Q1: 12,749 rows leaving it, 12,877 arriving, none both, none neither), so most rows arrive twice. The pieces are concatenated under one header and
# the duplicates removed at insert time by DISTINCT, which is exact because a row's key - itin_id,
# mkt_id, or (itin_id, seq_num) - is unique in every table. A row with no end in any of the 54
# would be lost; the cross-table check at the coupon unit (coupons = sum of tickets' coupons = sum
# of markets' mkt_coupons) is what would notice.
#
# Every piece is a tested zip kept on disk until the quarter is loaded, so an interrupted
# download resumes at the next geography.
db1b_form_download() {
    local k="$1" y="$2" q="$3" dir="$4" url geos g i=0 piece try csv want hdr rc
    csv="$dir/${k}_${y}_${q}.form.csv"
    # Assembled by an earlier run that died before loading it.
    [ -s "$csv" ] && { echo "$csv"; return 0; }
    url="$(db1b_form_url "$k")"
    mkdir -p "$dir/${k}_${y}_${q}"
    geos="$(python3 -I "$DATASET_DIR/form.py" "$url" geographies)" || { warn "$k: could not read the form's geographies"; return 1; }
    geos="$(grep -vx 'All' <<<"$geos")"
    [ "$(wc -l <<<"$geos")" -ge 50 ] || { warn "$k: only $(wc -l <<<"$geos") geographies on the form"; return 1; }
    want="$(db1b_header "$k" form)"
    printf '%s\r\n' "$want" > "$csv.part"
    while IFS= read -r g; do
        i=$((i + 1)); piece="$dir/${k}_${y}_${q}/$i.zip"
        # A geography with no rows that quarter is answered "No data available" (form.py exit
        # 3) and leaves a marker, so a resumed download does not ask again.
        [ -f "$piece.empty" ] && continue
        for try in 1 2 3 4; do
            [ -s "$piece" ] && unzip -tq "$piece" >/dev/null 2>&1 && break
            rm -f "$piece"
            rc=0; python3 -I "$DATASET_DIR/form.py" "$url" "$y" "$q" "$piece" "$g" || rc=$?
            [ "$rc" = 3 ] && { : > "$piece.empty"; break; }
            [ "$rc" = 0 ] && unzip -tq "$piece" >/dev/null 2>&1 && break
            rm -f "$piece"
            warn "$k $y Q$q $g: form export attempt $try failed"
            sleep $((try * 120))
        done
        [ -f "$piece.empty" ] && continue
        [ -s "$piece" ] || { warn "$k $y Q$q $g: no file after 4 attempts"; rm -f "$csv.part"; return 1; }
        hdr="$(db1b_csv_header "$piece")" || { rm -f "$csv.part"; return 1; }
        [ "$hdr" = "$want" ] || { warn "$k $y Q$q $g: unexpected header: $hdr"; rm -f "$csv.part"; return 1; }
        unzip -p "$piece" '*.csv' | tail -n +2 >> "$csv.part" || { rm -f "$csv.part"; return 1; }
    done <<<"$geos"
    mv "$csv.part" "$csv"
    rm -rf "${dir:?}/${k}_${y}_${q}"
    echo "$csv"
}

# db1b_loaded -> "<table>\t<year>\t<quarter>" for every unit in the ledger
db1b_loaded() {
    ch_query "SELECT table_name, year, quarter FROM \`$DB\`.db1b_quarters FINAL ORDER BY 1, 2, 3"
}

# db1b_pending -> "<Kind> <year> <quarter>" for every quarter not in the ledger, from DB1B_FROM to
# the current quarter. The PREZIP quarters come first, oldest first, and the form quarters after
# them: the form is the slow, fragile path, and a failure there must not hold up the files.
# Whether BTS has published a PREZIP quarter is decided later, by HEAD.
db1b_pending() {
    local loaded y q k t cy cq src
    loaded="$(db1b_loaded)" || die "could not read the ledger"
    cy="$(date -u +%Y)"; cq=$(( ($(date -u +%-m) + 2) / 3 ))
    for src in prezip form; do
        for y in $(seq "$DB1B_FROM" "$cy"); do
            for q in 1 2 3 4; do
                [ "$y" -lt "$cy" ] || [ "$q" -le "$cq" ] || continue
                for k in $DB1B_KINDS; do
                    [ "$(db1b_source "$k" "$y")" = "$src" ] || continue
                    t="$(db1b_table "$k")"
                    grep -qxF "$t	$y	$q" <<<"$loaded" || echo "$k $y $q"
                done
            done
        done
    done
}

# db1b_clear_unit <table> <year> <quarter> <query id> - remove what an unrecorded earlier attempt
# left for this quarter. Fails if anything is still there afterwards.
db1b_clear_unit() {
    local t="$1" y="$2" q="$3" qid="$4" n
    n="$(ch_query "SELECT count() FROM \`$DB\`.\`$t\` WHERE year = $y AND quarter = $q")" \
        || { warn "$t $y Q$q: could not count existing rows"; return 1; }
    [ "$n" = 0 ] && return 0
    warn "$t $y Q$q: $n rows present with no ledger row (an interrupted load); removing them"
    drop_parts_of "$t" "$qid"
    n="$(ch_query "SELECT count() FROM \`$DB\`.\`$t\` WHERE year = $y AND quarter = $q")" || return 1
    if [ "$n" != 0 ]; then
        warn "$t $y Q$q: $n rows survived the part drop (merged); deleting by quarter"
        ch_query "ALTER TABLE \`$DB\`.\`$t\` DELETE WHERE year = $y AND quarter = $q SETTINGS mutations_sync = 2" \
            || { warn "$t $y Q$q: the delete failed"; return 1; }
        n="$(ch_query "SELECT count() FROM \`$DB\`.\`$t\` WHERE year = $y AND quarter = $q")" || return 1
    fi
    [ "$n" = 0 ] || { warn "$t $y Q$q: still $n rows after clearing"; return 1; }
}

# db1b_csv_header <zip or csv> -> the CSV's first line, without its line end
# Read in Python, not `unzip -p | head`: SIGPIPE on unzip is exit 141 under pipefail.
db1b_csv_header() {
    python3 -I -c 'import sys, zipfile
p = sys.argv[1]
if zipfile.is_zipfile(p):
    z = zipfile.ZipFile(p); n = [x for x in z.namelist() if x.lower().endswith(".csv")]
    assert len(n) == 1, n
    f = z.open(n[0])
else:
    f = open(p, "rb")
print(f.readline().decode("ascii").rstrip("\r\n"))' "$1"
}

# db1b_cross_check <year> <quarter> - coupons, markets and tickets of one quarter describe the
# same trips: every coupon belongs to one itinerary and one market, so the coupon count must equal
# both the tickets' sum of `coupons` and the markets' sum of `mkt_coupons`. Exact in every
# quarter measured (2012 Q3: 9,350,414; 2025 Q2: 12,319,231 three ways). Prints the three numbers.
db1b_cross_check() {
    local y="$1" q="$2"
    ch_query "SELECT
        (SELECT count() FROM \`$DB\`.db1b_coupons WHERE year = $y AND quarter = $q),
        (SELECT sum(coupons) FROM \`$DB\`.db1b_tickets WHERE year = $y AND quarter = $q),
        (SELECT sum(mkt_coupons) FROM \`$DB\`.db1b_markets WHERE year = $y AND quarter = $q)"
}

# db1b_load_unit <Kind> <year> <quarter>
# Returns 0 loaded, 2 not published (404), 1 failed. A failure has already been cleaned up.
db1b_load_unit() {
    local k="$1" y="$2" q="$3" t src url head code len lm f name hdr want lines rows have qid sel cc c1 c2 c3
    local -a reader
    t="$(db1b_table "$k")"; src="$(db1b_source "$k" "$y")"
    if [ "$src" = prezip ]; then
        url="$(db1b_url "$k" "$y" "$q")"
        head="$(db1b_head "$url")"; read -r code len lm <<<"$head"
        case "$code" in
            200) ;;
            404) return 2 ;;
            *)   warn "$k $y Q$q: BTS answered HTTP $code"; return 1 ;;
        esac
        [ "$len" -gt 1000000 ] || { warn "$k $y Q$q: implausible size $len"; return 1; }
        f="$(db1b_download "$url" "$WORK_DIR/zips" "$len")" || return 1
        name="$(basename "$f")"
        r2_upload "$f" "$(r2_raw_prefix "$name")" || warn "$k $y Q$q: raw mirror failed"
        reader=(unzip -p "$f" '*.csv')
    else
        log "$k $y Q$q: asking the TranStats form for it, one geography at a time"
        f="$(db1b_form_download "$k" "$y" "$q" "$WORK_DIR/form")" || return 1
        len="$(stat -c %s "$f")"; lm="$(date -u +%s)"
        name="$(db1b_file "$k" "$y" "$q" | sed 's/\.zip$/.form.csv.gz/')"
        if r2_configured; then
            gzip -c "$f" > "$f.gz" && r2_upload "$f.gz" "$(r2_raw_prefix "$name")" || warn "$k $y Q$q: raw mirror failed"
            rm -f "$f.gz"
        fi
        reader=(cat "$f")
    fi

    hdr="$(db1b_csv_header "$f")" || { warn "$k $y Q$q: could not read the CSV header"; return 1; }
    want="$(db1b_header "$k" "$src")"
    [ "$hdr" = "$want" ] || { warn "$k $y Q$q: the $src header is not the expected one: $hdr"; return 1; }
    # The rows the file holds: its data lines, and for the form - whose pieces overlap - its
    # distinct data lines. awk counts a last line with no line end, which wc -l would not.
    if [ "$src" = prezip ]; then
        lines="$("${reader[@]}" | awk 'END { print NR - 1 }')"
    else
        lines="$(tail -n +2 "$f" | LC_ALL=C sort -u -S 2G -T "$WORK_DIR" | awk 'END { print NR }')"
    fi || { warn "$k $y Q$q: could not count lines"; return 1; }
    [ "${lines:-0}" -gt 0 ] || { warn "$k $y Q$q: the file has no data lines"; return 1; }

    qid="db1b-$t-$y-$q"
    db1b_clear_unit "$t" "$y" "$q" "$qid" || return 1
    log "$t $y Q$q: inserting $(printf "%'d" "$lines") rows from $name ($((len / 1048576)) MiB)"
    sel="$(db1b_select "$k" "$src")"
    [ "$src" = prezip ] || sel="${sel/FROM table/FROM (SELECT DISTINCT * FROM table)}"
    CH_INSERT_ARGS=(--min_insert_block_size_rows 4000000 --min_insert_block_size_bytes 1073741824 --max_insert_threads 4)
    if ! "${reader[@]}" | INSERT_QUERY_ID="$qid" ch_insert_local "$t" "$sel" \
            --input-format CSV --structure "$(db1b_structure "$k" "$src")" \
            --input_format_csv_skip_first_lines 1 --max_threads 8; then
        warn "$t $y Q$q: the insert failed; dropping its parts"
        drop_parts_of "$t" "$qid"
        return 1
    fi
    rows="$(inserted_rows "$qid")"
    have="$(ch_query "SELECT count() FROM \`$DB\`.\`$t\` WHERE year = $y AND quarter = $q")"
    if [ "$rows" != "$lines" ] || [ "$have" != "$lines" ]; then
        warn "$t $y Q$q: file has $lines rows, insert wrote $rows, table holds $have; undoing"
        db1b_clear_unit "$t" "$y" "$q" "$qid" || true
        return 1
    fi
    # The coupons come last in a quarter, so the three tables can be checked against each other
    # before the quarter is recorded as done. For the form this is the completeness check of the
    # geography split, and a failure undoes the coupons; for a PREZIP file it is what BTS
    # published, so a mismatch is reported and the monitor keeps it visible.
    if [ "$k" = Coupon ]; then
        cc="$(db1b_cross_check "$y" "$q")" || cc=""
        read -r c1 c2 c3 <<<"$cc"
        if [ -z "$cc" ] || [ "$c1" != "$c2" ] || [ "$c1" != "$c3" ]; then
            if [ "$src" = form ]; then
                warn "$y Q$q: coupons $c1, tickets' coupons $c2, markets' coupons $c3 - the geography split lost rows; undoing the coupons"
                db1b_clear_unit "$t" "$y" "$q" "$qid" || true
                return 1
            fi
            warn "$y Q$q: coupons $c1, tickets' coupons $c2, markets' coupons $c3 disagree in BTS's own files"
        fi
    fi
    ch_query "INSERT INTO \`$DB\`.db1b_quarters VALUES ('$t', $y, $q, $rows, '$name', $len, $lm, now())" \
        || { warn "$t $y Q$q: loaded but the ledger row failed; the next run will clear and reload it"; return 1; }
    rm -f "$f"
    log "$t $y Q$q: $(printf "%'d" "$rows") rows"
}

# db1b_run - load every pending unit that BTS has published. Stops at the first failure: a
# failure here is a refusing server or a changed file, and carrying on would only turn it into a
# silently partial table (loaders-burn-queue-on-block).
db1b_run() {
    local k y q rc loaded=0 unpublished=0
    while read -r k y q; do
        [ -n "$k" ] || continue
        rc=0; db1b_load_unit "$k" "$y" "$q" || rc=$?
        case "$rc" in
            0) loaded=$((loaded + 1)) ;;
            2) unpublished=$((unpublished + 1)) ;;
            *) die "$k $y Q$q failed; stopping (loaded $loaded this run)" ;;
        esac
    done < <(db1b_pending)
    log "loaded $loaded table-quarters; $unpublished not yet published by BTS"
}
