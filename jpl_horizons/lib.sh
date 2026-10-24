# JPL Horizons, through the API at https://ssd.jpl.nasa.gov/api/horizons.api
#
# Horizons is a calculator, not a file: it integrates an ephemeris on demand for whatever body,
# centre, frame and step size you ask for. That makes it the opposite of everything else in this
# collection, and it is why this loader is shaped the way it is - it has to decide what to ask for,
# and the answer becomes the dataset.
#
# What it asks for: every spacecraft Horizons knows (negative ids in its major-body list), sampled
# once a day across the whole span its navigation team has reconstructed, as state vectors relative
# to the solar system barycentre in the ecliptic frame of J2000.
#
# JPL's fair use policy allows one request at a time and asks for an application-specific
# User-Agent with contact details, so nothing here runs in parallel. Two requests per spacecraft -
# one for the trajectory span, one for the vectors - is about 550 requests for the whole dataset.

HORIZONS_API="https://ssd.jpl.nasa.gov/api/horizons.api"
HORIZONS_UA="ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets; milovidov@clickhouse.com)"
HORIZONS_CENTER="${HORIZONS_CENTER:-500@0}"    # solar system barycentre
HORIZONS_STEP="${HORIZONS_STEP:-1 d}"

# horizons_get <destination> <curl --data-urlencode args...>
horizons_get() {
    local dest="$1"; shift
    local code
    code="$(curl -sSG --max-time 900 -A "$HORIZONS_UA" "$HORIZONS_API" "$@" -o "$dest" -w '%{http_code}' || echo 000)"
    [ "$code" = 200 ] || die "Horizons returned HTTP $code (fair use policy: back off rather than retry in a loop)"
}

# horizons_spacecraft_list -> "<spkid>\t<name>" for every spacecraft, from the major-body list.
# Spacecraft are the negative ids; Horizons prints them in a fixed-width table.
horizons_spacecraft_list() {
    cd "$WORK_DIR"
    [ -s majorbodies.txt ] || horizons_get majorbodies.txt --data-urlencode "format=text" --data-urlencode "COMMAND='MB'"
    # The table is fixed-width - ID# in the first 9 columns, Name in 12-45, then Designation and
    # aliases - so it is cut by position. Splitting on whitespace would fold the designation and the
    # aliases into the name, and every craft with a two-word name would come out wrong.
    grep -E '^\s*-[0-9]+' majorbodies.txt \
        | awk '{ id = substr($0, 1, 9); name = substr($0, 12, 34); desig = substr($0, 47, 12)
                 gsub(/^ +| +$/, "", id); gsub(/^ +| +$/, "", name); gsub(/^ +| +$/, "", desig)
                 # The Name column is 34 wide and a few names overflow it, so the "(spacecraft)"
                 # suffix can arrive cut off mid-word; match the fragment, not the whole word.
                 sub(/ *\([Ss]pace.*$/, "", name)
                 # One object (-136134) is listed with a designation and no name at all.
                 if (name == "") name = desig
                 if (id != "" && name != "") print id "\t" name }'
}

# horizons_span <spkid> -> "<start>\t<stop>" in ISO form, or empty if Horizons has no trajectory.
#
# By asking for an instant Horizons cannot answer. The object-data block does describe each craft's
# trajectory, but in prose that differs per mission - Cassini has a nine-row segment table, Voyager
# has two paragraphs with single-digit days, JWST has no such block at all - whereas the refusal is
# one sentence in one format for every target:
#   No ephemeris for target "..." prior to A.D. 1977-SEP-05 13:59:24.3830 TDB
# Two requests, and the answer is exact rather than parsed out of a mission description.
horizons_span() {
    local id="$1" lo hi
    local f="$WORK_DIR/span-$id"
    if [ ! -s "$f" ]; then
        horizons_get "$f.lo" --data-urlencode "format=text" --data-urlencode "COMMAND='$id'" \
            --data-urlencode "OBJ_DATA='NO'" --data-urlencode "MAKE_EPHEM='YES'" \
            --data-urlencode "EPHEM_TYPE='VECTORS'" --data-urlencode "CENTER='$HORIZONS_CENTER'" \
            --data-urlencode "START_TIME='1700-01-01'" --data-urlencode "STOP_TIME='1700-01-02'" \
            --data-urlencode "STEP_SIZE='1 d'"
        horizons_get "$f.hi" --data-urlencode "format=text" --data-urlencode "COMMAND='$id'" \
            --data-urlencode "OBJ_DATA='NO'" --data-urlencode "MAKE_EPHEM='YES'" \
            --data-urlencode "EPHEM_TYPE='VECTORS'" --data-urlencode "CENTER='$HORIZONS_CENTER'" \
            --data-urlencode "START_TIME='2450-01-01'" --data-urlencode "STOP_TIME='2450-01-02'" \
            --data-urlencode "STEP_SIZE='1 d'"
        cat "$f.lo" "$f.hi" > "$f"; rm -f "$f.lo" "$f.hi"
    fi
    python3 - "$f" <<'PY'
import re, sys
text = open(sys.argv[1], errors='replace').read()
MON = dict(zip('JAN FEB MAR APR MAY JUN JUL AUG SEP OCT NOV DEC'.split(),
               [f'{m:02d}' for m in range(1, 13)]))
def find(word):
    m = re.search(r'No ephemeris for target ".*?" ' + word +
                  r' A\.D\. (\d{4})-([A-Z]{3})-(\d{2}) (\d{2}:\d{2}:\d{2})', text)
    return f'{m.group(1)}-{MON[m.group(2)]}-{m.group(3)} {m.group(4)}' if m else None
lo, hi = find('prior to'), find('after')
if lo and hi:
    print(f'{lo}\t{hi}')
PY
}

# horizons_vectors <spkid> <start> <stop> <destination csv>
# VEC_TABLE=2 is position and velocity; CSV_FORMAT turns the fixed-width block into something that
# does not need a column-position parser.
#
# A window inside a spacecraft's outer bounds can still fail, because some trajectories have holes:
# DART is reconstructed to its impact in 2022 and then predicted again out to 2099, with nothing in
# between, and one request spanning the gap returns no rows at all rather than the part it could
# compute. Horizons names the instant it gave up on -
#   Insufficient ephemeris data has been loaded to compute the state of -135 (DART) ...
#   at the ephemeris epoch 2025 JUL 15 00:00:00.000
# - so the retry asks again up to the day before that, and what exists is kept instead of the craft
# being dropped. Three attempts, because a trajectory may have more than one hole.
horizons_vectors() {
    local id="$1" start="$2" stop="$3" dest="$4" attempt=0 gap
    while [ "$attempt" -lt 3 ]; do
        attempt=$((attempt + 1))
        horizons_get "$dest.raw" \
            --data-urlencode "format=text" --data-urlencode "COMMAND='$id'" \
            --data-urlencode "OBJ_DATA='NO'" --data-urlencode "MAKE_EPHEM='YES'" \
            --data-urlencode "EPHEM_TYPE='VECTORS'" --data-urlencode "CENTER='$HORIZONS_CENTER'" \
            --data-urlencode "START_TIME='$start'" --data-urlencode "STOP_TIME='$stop'" \
            --data-urlencode "STEP_SIZE='$HORIZONS_STEP'" --data-urlencode "VEC_TABLE='2'" \
            --data-urlencode "CSV_FORMAT='YES'"
        # Everything outside $$SOE/$$EOE is a header describing the request; the rows are between.
        sed -n '/\$\$SOE/,/\$\$EOE/p' "$dest.raw" | sed '1d;$d' > "$dest"
        if [ -s "$dest" ]; then rm -f "$dest.raw"; return 0; fi
        gap="$(python3 - "$dest.raw" <<'PY'
import re, sys
m = re.search(r'at the ephemeris epoch (\d{4}) ([A-Z]{3}) (\d{2})', open(sys.argv[1], errors='replace').read())
if m:
    MON = dict(zip('JAN FEB MAR APR MAY JUN JUL AUG SEP OCT NOV DEC'.split(),
                   [f'{x:02d}' for x in range(1, 13)]))
    print(f'{m.group(1)}-{MON[m.group(2)]}-{m.group(3)}')
PY
)"
        rm -f "$dest.raw"
        [ -n "$gap" ] || return 1
        stop="$(date -u -d "$gap -1 day" +%F)"
        [[ "$start" < "$stop" ]] || return 1
        log "$id: ephemeris has a hole at $gap; asking again up to $stop"
    done
    return 1
}

# horizons_load <spacecraft table> <vectors table>
# Serial by policy and by necessity. For each spacecraft: find the window Horizons will answer for,
# record it, then ask for one position a day across it.
#
# The window is clipped at today. Horizons will happily integrate Voyager 1 out to 2100 and JWST to
# 2031, but those are predictions, and a table that mixes seventy years of extrapolation in with
# reconstructed tracking without saying which is which is worse than one that stops at the present.
# The span table keeps the true window, so a reader can see how much further Horizons would go.
horizons_load() {
    cd "$WORK_DIR"
    local sc_t="$1" v_t="$2" id name span start stop f n done_n=0 skipped=0
    local today; today="$(date -u +%Y-%m-%d)"
    local sc_s
    sc_s="$(create_staging "$sc_t")"
    : > spacecraft.tsv
    while IFS=$'\t' read -r id name; do
        [ -n "$id" ] || continue
        span="$(horizons_span "$id" || true)"
        if [ -z "$span" ]; then
            skipped=$((skipped + 1)); log "$id $name: Horizons has no trajectory window; skipped"
            continue
        fi
        IFS=$'\t' read -r start stop <<<"$span"
        printf '%s\t%s\t%s\t%s\n' "$id" "$name" "$start" "$stop" >> spacecraft.tsv
        # The window is given to the second - Voyager 1 starts at 1977-09-05 13:59:24 - and asking
        # from midnight of that date is asking for an instant before the ephemeris exists, which
        # Horizons refuses outright. So step inside the window by a day at each end. Two days out of
        # a trajectory sampled daily costs nothing; being refused costs the whole spacecraft.
        local from to
        from="$(date -u -d "${start%% *} +1 day" +%F)"
        to="$(date -u -d "${stop%% *} -1 day" +%F)"
        [[ "$to" < "$today" ]] || to="$today"
        if [ "${HORIZONS_INCREMENTAL:-0}" = 1 ]; then
            local have; have="$(ch_query "SELECT ifNull(toString(toDate(max(time))), '') FROM \`$DB\`.\`$v_t\` WHERE spkid = $id")"
            [ -z "$have" ] || from="$have"
        fi
        if [[ "$from" > "$to" ]] || [ "$from" = "$to" ]; then
            log "$id $name: nothing new"; continue
        fi
        f="vec-$id.csv"
        if ! horizons_vectors "$id" "$from" "$to" "$f"; then
            warn "$id $name: no vectors for $from..$to"; continue
        fi
        ch_insert_local "$v_t" "
            SELECT $id AS spkid,
                   -- '  A.D. 2026-Sep-01 00:00:00.0000'. ClickHouse's best-effort parser does not
                   -- take a three-letter month in that position, so the format is given explicitly.
                   parseDateTime64OrNull(replaceOne(trim(BOTH ' ' FROM c2), 'A.D. ', ''),
                                         '%Y-%b-%d %H:%i:%S.%f', 'UTC') AS time,
                   c1 AS jdtdb, c3 AS x, c4 AS y, c5 AS z, c6 AS vx, c7 AS vy, c8 AS vz,
                   now() AS retrieved_at
            FROM file('$f', CSV,
                'c1 Float64, c2 String, c3 Float64, c4 Float64, c5 Float64,
                 c6 Float64, c7 Float64, c8 Float64')"
        n="$(wc -l < "$f")"; rm -f "$f"
        done_n=$((done_n + 1))
        log "$id $name: $n days, $from .. $to"
    done < <(horizons_spacecraft_list)
    # One insert at the end rather than 276: a name may contain an apostrophe (Chang'e does), and a
    # TSV sidesteps quoting it into a VALUES clause entirely.
    ch_insert_local "$sc_s" "
        SELECT toInt32(c1) AS spkid, c2 AS name,
               toDateTime64(c3, 3) AS ephem_start, toDateTime64(c4, 3) AS ephem_stop,
               now() AS retrieved_at
        FROM file('spacecraft.tsv', TSV, 'c1 String, c2 String, c3 String, c4 String')"
    replace_from_staging "$sc_t" "$sc_s"
    log "$done_n spacecraft loaded, $skipped without a trajectory window"
}
