# UCDP - the Uppsala Conflict Data Program: every recorded event of organised violence since 1989,
# and the conflict-, dyad- and actor-year datasets built from them.
#
# https://ucdp.uu.se/downloads/ - CC BY 4.0, stated on the downloads page itself: "All datasets are
# free of charge and licensed under CC BY 4.0 - you are free to use and redistribute them provided
# you cite the relevant publications listed with each dataset."
#
# What is read, all from ucdp.uu.se/downloads/:
#
#   ged/ged<NNN>-csv.zip                 the Georeferenced Event Dataset, the current yearly version
#                                        (26.1 covers 1989-2025: 417,968 events)
#   candidateged/GEDEvent_v<...>.csv     every UCDP Candidate release since 2018 - the monthly
#                                        near-real-time events (v26_0_10 is October 2026) and the
#                                        cumulative quarterly re-issues (v26_01_26_09 is January to
#                                        September 2026), 131 files
#   ucdpprio/, dyadic/, nsos/, brd/,     the yearly conflict-level datasets: UCDP/PRIO armed
#   actor/                               conflict, dyadic, non-state, one-sided, battle-related
#                                        deaths (dyad and conflict level) and the actor list
#
# Everything together is about 650 MB of CSV and reads in seconds, so there is no incremental path:
# when the set of files on the downloads pages changes (a new candidate month, a new yearly
# version) every table is rebuilt from local copies through its own staging table and swapped in.
# A replace cannot double anything.
#
# Traps in the source, each handled here:
#   - The candidate files are not one shape. 128 have the 49-column header (one with a UTF-8 BOM),
#     v24_0_10 has an extra leading "#" column of row numbers, and v24_0_1 has no header at all.
#     Each file's first line is classified and read positionally with the matching skip and
#     offset; a first line that is none of the three stops the build.
#   - The candidate page links are wrong in two places. "26.0.9 CSV" points at the 26.0.8 file,
#     and "26.01.26.10 CSV" points at a file that 404s. So the monthly names are also probed
#     directly (GEDEvent_v<yy>_0_<m>.csv for every month since 2018), which is how 26.0.9 is
#     found, and a linked file that 404s is skipped with a warning - more than a few of those and
#     the build stops.
#   - Candidate actor and conflict ids are not always numbers. A side that UCDP has not coded yet
#     carries a placeholder like XXX490 or 2-XXX482 in the *_dset_id columns, so those are
#     strings; the *_new_id columns are always numeric and are typed so.
#   - active_year is 'true'/'false' in GED and in candidate releases since 2022, '1'/'0' before.
#   - Multi-valued fields (side ids, Gleditsch-Ward codes, regions) are comma-separated lists,
#     sometimes with doubled spaces or a trailing comma; they are split into arrays and every
#     element must parse as a number.
#   - The actor list is not UTF-8 (Windows-1252: Hyderabad's "Nizām"), and carries 59 entirely
#     empty rows. Any non-UTF-8 file is converted from Windows-1252; empty rows are dropped.
#   - GED's CSV has line breaks inside quoted fields, so `wc -l` overstates the events by a fifth.
#     Row counts are taken with Python's csv module, independently of ClickHouse, and every
#     staged table must match them exactly.

UCDP_BASE="${UCDP_BASE:-https://ucdp.uu.se/downloads}"
UCDP_UA="${UCDP_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
# The first year of candidate releases. Earlier ones do not exist.
UCDP_CANDIDATE_FROM="${UCDP_CANDIDATE_FROM:-18}"
# How many linked candidate files may 404 before it is taken as the site refusing us. One is
# known (26.01.26.10, 2026-11-28).
UCDP_MAX_DEAD_LINKS="${UCDP_MAX_DEAD_LINKS:-3}"

# The tables built from one file each, and the pattern of that file's name on the downloads page.
UCDP_YEARLY="ucdp_ged ged/ged[0-9]+-csv\.zip
ucdp_conflicts ucdpprio/ucdp-prio-acd-[0-9]+-csv\.zip
ucdp_dyads dyadic/ucdp-dyadic-[0-9]+-csv\.zip
ucdp_nonstate nsos/ucdp-nonstate-[0-9]+-csv\.zip
ucdp_onesided nsos/ucdp-onesided-[0-9]+-csv\.zip
ucdp_battle_deaths brd/ucdp-brd-dyadic-[0-9]+-csv\.zip
ucdp_battle_deaths_conflict brd/ucdp-brd-conf-[0-9]+-csv\.zip
ucdp_actors actor/ucdp-actor-[0-9]+-csv\.zip"

# The GED/candidate column sequence, in file order.
UCDP_GED_COLUMNS='id,relid,year,active_year,code_status,type_of_violence,conflict_dset_id,conflict_new_id,conflict_name,dyad_dset_id,dyad_new_id,dyad_name,side_a_dset_id,side_a_new_id,side_a,side_b_dset_id,side_b_new_id,side_b,number_of_sources,source_article,source_office,source_date,source_headline,source_original,where_prec,where_coordinates,where_description,adm_1,adm_2,latitude,longitude,geom_wkt,priogrid_gid,country,country_id,region,event_clarity,date_prec,date_start,date_end,deaths_a,deaths_b,deaths_civilians,deaths_unknown,best,high,low,gwnoa,gwnob'

# The header every yearly file must carry, exactly, in this order.
ucdp_expected_header() {
    case "$1" in
        ucdp_ged) echo "$UCDP_GED_COLUMNS" ;;
        ucdp_conflicts) echo 'conflict_id,location,side_a,side_a_id,side_a_2nd,side_b,side_b_id,side_b_2nd,incompatibility,territory_name,year,intensity_level,cumulative_intensity,type_of_conflict,start_date,start_prec,start_date2,start_prec2,ep_end,ep_end_date,ep_end_prec,gwno_a,gwno_a_2nd,gwno_b,gwno_b_2nd,gwno_loc,region,version' ;;
        ucdp_dyads) echo 'dyad_id,conflict_id,location,side_a,side_a_id,side_a_2nd,side_b,side_b_id,side_b_2nd,incompatibility,territory_name,year,intensity_level,type_of_conflict,start_date,start_prec,start_date2,start_prec2,gwno_a,gwno_a_2nd,gwno_b,gwno_b_2nd,gwno_loc,region,version' ;;
        ucdp_nonstate) echo 'conflict_id,dyad_id,org,side_a_name,side_a_name_fulltext,side_a_name_mothertongue,side_a_id,side_a_components,side_a_2nd,gwno_a_2nd,side_b_name,side_b_name_fulltext,side_b_name_mothertongue,side_b_id,side_b_components,side_b_2nd,gwno_b_2nd,start_date,start_prec,start_date2,start_prec2,ep_end,ep_end_date,ep_end_prec,year,best_fatality_estimate,low_fatality_estimate,high_fatality_estimate,location,gwno_location,region,version' ;;
        ucdp_onesided) echo 'conflict_id,dyad_id,actor_id,coalition_components,actor_name,actor_name_fulltext,actor_name_mothertongue,year,best_fatality_estimate,low_fatality_estimate,high_fatality_estimate,is_government_actor,location,gwno_location,gwnoa,region,version' ;;
        ucdp_battle_deaths|ucdp_battle_deaths_conflict) echo 'conflict_id,dyad_id,location_inc,side_a,side_a_id,side_a_2nd,side_b,side_b_id,side_b_2nd,incompatibility,territory_name,year,bd_best,bd_low,bd_high,type_of_conflict,battle_location,gwno_a,gwno_a_2nd,gwno_b,gwno_b_2nd,gwno_loc,gwno_battle,region,version' ;;
        ucdp_actors) echo 'ActorId,NameData,NameOrig,NameOrigFull,NameOrigFullEng,NameChange,NewName,NewNameFullMotherTongue,NewNameFullEng,Org,ConflictId,DyadId,PrimaryParty,OSID,OSCoalition,OSCoalitionID,NSID,NSCoalition,NSCoalitionID,Splinter,NamePrev,ActorIdPrev,SplitTemp,NameSplitTemp,ActorIdSplitTemp,Alliance,NameAlliance,ActorIdAlliance,JoinGroup,GroupName,ActorIdGroup,Location,GWNOLoc,Region,Version' ;;
        *) die "no header known for $1" ;;
    esac
}

# ucdp_first_line <csv> - the first line, without BOM, quotes or CR. Read with head -c so a
# multi-gigabyte line cannot be pulled into memory, and without a pipe that SIGPIPEs under -e.
ucdp_first_line() {
    local l
    l="$(head -c 8192 "$1")"
    l="${l%%$'\n'*}"
    l="${l#$'\xef\xbb\xbf'}"
    l="${l//$'\r'/}"
    printf '%s' "${l//\"/}"
}

# ucdp_get <url> <dest> - 0 on success, 4 on a 404, and the run stops on anything else: a 403,
# a 429 or a dead connection means the site is refusing us, and going on would turn every later
# file into a gap.
ucdp_get() {
    local url="$1" dest="$2" code
    mkdir -p "$(dirname "$dest")"
    code="$(curl -sS -L --retry 3 --retry-delay 10 --max-time 1800 -A "$UCDP_UA" \
                 -o "$dest.part" -w '%{http_code}' "$url")" || code="${code:-000}"
    case "$code" in
        200) mv -f "$dest.part" "$dest"; return 0 ;;
        404) rm -f "$dest.part"; return 4 ;;
        *)   rm -f "$dest.part"; die "$url answered HTTP $code; stopping rather than loading a partial collection" ;;
    esac
}

# ucdp_head_ok <url> - whether a file exists (200 to a HEAD); dies on a refusal.
ucdp_head_ok() {
    local code
    code="$(curl -sS -I -L --retry 3 --retry-delay 10 --max-time 120 -A "$UCDP_UA" \
                 -o /dev/null -w '%{http_code}' "$1")" || code="${code:-000}"
    case "$code" in
        200) return 0 ;;
        404) return 1 ;;
        *)   die "$1 answered HTTP $code to a HEAD; stopping" ;;
    esac
}

# ucdp_catalogue <dir> - writes <dir>/catalogue.tsv: "<table>\t<url>" for every file to load.
ucdp_catalogue() {
    local dir="$1" pages="$1/pages" t pat urls n yy m u
    mkdir -p "$pages"
    ucdp_get "$UCDP_BASE/" "$pages/index.html" || die "the downloads page is gone"
    ucdp_get "$UCDP_BASE/olddw.html" "$pages/olddw.html" || die "the older-versions page is gone"
    : > "$dir/catalogue.tmp"
    while read -r t pat; do
        urls="$(grep -oE "$UCDP_BASE/$pat" "$pages/index.html" | sort -u)"
        n="$(grep -c . <<<"$urls" || true)"
        [ "$n" = 1 ] || die "$t: expected one link matching $pat on the downloads page, found $n"
        printf '%s\t%s\n' "$t" "$urls" >> "$dir/catalogue.tmp"
    done <<<"$UCDP_YEARLY"

    # Candidate releases: what the two pages link, plus every monthly name probed directly.
    grep -ohE "$UCDP_BASE/candidateged/GEDE[Vv]ent_v[0-9_]+\.csv" "$pages/index.html" "$pages/olddw.html" \
        | sort -u > "$dir/candidate-linked.txt"
    cp "$dir/candidate-linked.txt" "$dir/candidate.txt"
    for ((yy = UCDP_CANDIDATE_FROM; yy <= $(date -u +%y); yy++)); do
        for m in $(seq 1 12); do
            u="$UCDP_BASE/candidateged/GEDEvent_v${yy}_0_${m}.csv"
            grep -qixF "$u" "$dir/candidate-linked.txt" && continue
            # Months that have not happened yet cannot have a release.
            [ "$((2000 + yy))-$(printf %02d "$m")" \< "$(date -u +%Y-%m)" ] || continue
            if ucdp_head_ok "$u"; then
                log "candidate release ${yy}.0.${m} exists but is not linked; adding it"
                echo "$u" >> "$dir/candidate.txt"
            fi
        done
    done
    n="$(sort -u "$dir/candidate.txt" | grep -c . || true)"
    # 132 on 2026-11-28; a page that lost its list would show as a collapse here.
    [ "$n" -ge "${UCDP_MIN_CANDIDATE_FILES:-120}" ] || die "only $n candidate releases listed; the pages have changed"
    sort -u "$dir/candidate.txt" | sed 's/^/ucdp_ged_candidate\t/' >> "$dir/catalogue.tmp"
    mv "$dir/catalogue.tmp" "$dir/catalogue.tsv"
}

# ucdp_fetch_all <catalogue> <src dir> - downloads what is not there yet, unzips the yearly files,
# converts anything that is not UTF-8, and writes <src>/files.tsv:
# "<table>\t<url>\t<local csv>\t<bytes>\t<release>". Files already present are not fetched again:
# every name on the downloads pages carries its version.
ucdp_fetch_all() {
    local cat="$1" src="$2" t url f csv dead=0 rel inner
    : > "$src/files.tmp"
    while IFS=$'\t' read -r t url; do
        f="$src/$(basename "$url")"
        if [ ! -s "$f" ]; then
            log "fetching $url"
            if ! ucdp_get "$url" "$f"; then
                dead=$((dead + 1))
                warn "$url is linked but does not exist (404); skipping it"
                [ "$dead" -le "$UCDP_MAX_DEAD_LINKS" ] || die "$dead linked files 404; stopping"
                continue
            fi
        fi
        case "$f" in
            *.zip)
                csv="$src/$(basename "$f" .zip).d"
                if [ ! -d "$csv" ]; then
                    rm -rf "$csv.tmp"; mkdir -p "$csv.tmp"
                    unzip -q -o "$f" -d "$csv.tmp" || die "could not unpack $f"
                    mv "$csv.tmp" "$csv"
                fi
                inner="$(find "$csv" -type f -iname '*.csv')"
                [ "$(grep -c . <<<"$inner")" = 1 ] || die "$f: expected exactly one CSV inside, found: $inner"
                csv="$inner"
                rel="$(grep -oE '[0-9]+' <<<"$(basename "$url")" | tail -1 | sed -E 's/^([0-9]+)([0-9])$/\1.\2/')" ;;
            *)
                csv="$f"
                rel="$(basename "$url" .csv | sed -E 's/^GEDE[Vv]ent_v//; s/_/./g')" ;;
        esac
        ucdp_utf8 "$csv"
        printf '%s\t%s\t%s\t%s\t%s\n' "$t" "$url" "$csv" "$(stat -c %s "$f")" "$rel" >> "$src/files.tmp"
    done < "$cat"
    mv "$src/files.tmp" "$src/files.tsv"
}

# ucdp_utf8 <csv> - converts a Windows-1252 file to UTF-8 in place (the actor list is one).
ucdp_utf8() {
    iconv -f UTF-8 -t UTF-8 "$1" > /dev/null 2>&1 && return 0
    warn "$(basename "$1") is not UTF-8; converting from Windows-1252"
    iconv -f WINDOWS-1252 -t UTF-8 "$1" > "$1.utf8" || die "could not convert $1"
    mv -f "$1.utf8" "$1"
}

# ucdp_candidate_shape <csv> - header | hash | none, or dies.
ucdp_candidate_shape() {
    local h
    h="$(ucdp_first_line "$1")"
    if [ "$h" = "$UCDP_GED_COLUMNS" ]; then echo header
    elif [ "$h" = "#,$UCDP_GED_COLUMNS" ]; then echo hash
    elif [[ "$h" =~ ^[0-9]+,[A-Z]{2,4}-[0-9]{4}-[0-9]-[0-9] ]]; then echo none
    else die "$1: first line is neither the known header nor an event: ${h:0:200}"
    fi
}

# ucdp_count_rows <csv> <records to skip> - CSV records after the header, not counting rows in
# which every field is empty. Python's csv module, so the count does not depend on ClickHouse
# having read the file the way the loader asked it to.
ucdp_count_rows() {
    python3 -I -c '
import csv, sys
csv.field_size_limit(1 << 30)
n = 0
with open(sys.argv[1], newline="", encoding="utf-8-sig") as f:
    r = csv.reader(f)
    for _ in range(int(sys.argv[2])):
        next(r)
    for row in r:
        if any(x.strip() for x in row):
            n += 1
print(n)
' "$1" "$2"
}

# ---------------------------------------------------------------------------------------------
# SQL. Everything is read as String and converted explicitly; a value that does not parse stops
# the build (toUInt32 and friends throw) rather than becoming a zero.

# A comma- or semicolon-separated list of numbers as an array.
ucdp_ids() { printf "arrayMap(v -> to%s(v), arrayFilter(v -> v != '', arrayMap(v -> trimBoth(v), splitByRegexp('[,;]', %s))))" "${2:-UInt32}" "$1"; }
# An optional number or date.
ucdp_opt() { printf "if(trimBoth(%s) = '', NULL, to%s(trimBoth(%s)))" "$1" "$2" "$1"; }
# The structure for file(): c1 ... cN, all String.
ucdp_struct() { local i out=""; for ((i = 1; i <= $1; i++)); do out+="${out:+, }c$i String"; done; echo "$out"; }

# ucdp_events_columns <offset> - the GED/candidate expressions over c<offset+1>...
ucdp_events_columns() {
    local o="$1" n i
    local -a c
    for ((i = 1; i <= 49; i++)); do c[i]="c$((i + o))"; done
    cat <<SQL
    toUInt64(${c[1]}) AS id,
    ${c[2]} AS relid,
    toUInt16(${c[3]}) AS year,
    CAST(${c[4]}, 'Bool') AS active_year,
    ${c[5]} AS code_status,
    toUInt8(${c[6]}) AS type_of_violence,
    trimBoth(${c[7]}) AS conflict_dset_id,
    toUInt32(trimBoth(${c[8]})) AS conflict_new_id,
    ${c[9]} AS conflict_name,
    trimBoth(${c[10]}) AS dyad_dset_id,
    toUInt32(trimBoth(${c[11]})) AS dyad_new_id,
    ${c[12]} AS dyad_name,
    trimBoth(${c[13]}) AS side_a_dset_id,
    toUInt32(trimBoth(${c[14]})) AS side_a_new_id,
    ${c[15]} AS side_a,
    trimBoth(${c[16]}) AS side_b_dset_id,
    toUInt32(trimBoth(${c[17]})) AS side_b_new_id,
    ${c[18]} AS side_b,
    toInt16(${c[19]}) AS number_of_sources,
    ${c[20]} AS source_article,
    ${c[21]} AS source_office,
    ${c[22]} AS source_date,
    ${c[23]} AS source_headline,
    ${c[24]} AS source_original,
    toUInt8(${c[25]}) AS where_prec,
    ${c[26]} AS where_coordinates,
    ${c[27]} AS where_description,
    ${c[28]} AS adm_1,
    ${c[29]} AS adm_2,
    $(ucdp_opt "${c[30]}" Float64) AS latitude,
    $(ucdp_opt "${c[31]}" Float64) AS longitude,
    ${c[32]} AS geom_wkt,
    toInt32(${c[33]}) AS priogrid_gid,
    ${c[34]} AS country,
    $(ucdp_opt "${c[35]}" UInt16) AS country_id,
    ${c[36]} AS region,
    toUInt8(${c[37]}) AS event_clarity,
    toUInt8(${c[38]}) AS date_prec,
    toDate(substring(${c[39]}, 1, 10)) AS date_start,
    toDate(substring(${c[40]}, 1, 10)) AS date_end,
    toUInt32(${c[41]}) AS deaths_a,
    toUInt32(${c[42]}) AS deaths_b,
    toUInt32(${c[43]}) AS deaths_civilians,
    toUInt32(${c[44]}) AS deaths_unknown,
    toUInt32(${c[45]}) AS best,
    toUInt32(${c[46]}) AS high,
    toUInt32(${c[47]}) AS low,
    ${c[48]} AS gwnoa,
    ${c[49]} AS gwnob
SQL
}

# ucdp_select <table> <csv> - the SELECT for a yearly table.
ucdp_select() {
    local t="$1" f="$2"
    case "$t" in
    ucdp_ged) cat <<SQL
SELECT
$(ucdp_events_columns 0)
FROM file('$f', CSV, '$(ucdp_struct 49)')
SETTINGS input_format_csv_skip_first_lines = 1
SQL
    ;;
    ucdp_conflicts) cat <<SQL
SELECT
    toUInt32(c1) AS conflict_id, c2 AS location,
    c3 AS side_a, $(ucdp_ids c4) AS side_a_id, c5 AS side_a_2nd,
    c6 AS side_b, $(ucdp_ids c7) AS side_b_id, c8 AS side_b_2nd,
    toUInt8(c9) AS incompatibility, c10 AS territory_name, toUInt16(c11) AS year,
    toUInt8(c12) AS intensity_level, toUInt8(c13) AS cumulative_intensity, toUInt8(c14) AS type_of_conflict,
    toDate32(c15) AS start_date, toUInt8(c16) AS start_prec, toDate32(c17) AS start_date2, toUInt8(c18) AS start_prec2,
    toUInt8(c19) AS ep_end, $(ucdp_opt c20 Date32) AS ep_end_date, $(ucdp_opt c21 UInt8) AS ep_end_prec,
    $(ucdp_ids c22 UInt16) AS gwno_a, $(ucdp_ids c23 UInt16) AS gwno_a_2nd,
    $(ucdp_ids c24 UInt16) AS gwno_b, $(ucdp_ids c25 UInt16) AS gwno_b_2nd,
    $(ucdp_ids c26 UInt16) AS gwno_loc, $(ucdp_ids c27 UInt8) AS region, c28 AS version
FROM file('$f', CSV, '$(ucdp_struct 28)')
SETTINGS input_format_csv_skip_first_lines = 1
SQL
    ;;
    ucdp_dyads) cat <<SQL
SELECT
    toUInt32(c1) AS dyad_id, toUInt32(c2) AS conflict_id, c3 AS location,
    c4 AS side_a, $(ucdp_ids c5) AS side_a_id, c6 AS side_a_2nd,
    c7 AS side_b, $(ucdp_ids c8) AS side_b_id, c9 AS side_b_2nd,
    toUInt8(c10) AS incompatibility, c11 AS territory_name, toUInt16(c12) AS year,
    toUInt8(c13) AS intensity_level, toUInt8(c14) AS type_of_conflict,
    toDate32(c15) AS start_date, toUInt8(c16) AS start_prec, toDate32(c17) AS start_date2, toUInt8(c18) AS start_prec2,
    $(ucdp_ids c19 UInt16) AS gwno_a, $(ucdp_ids c20 UInt16) AS gwno_a_2nd,
    $(ucdp_ids c21 UInt16) AS gwno_b, $(ucdp_ids c22 UInt16) AS gwno_b_2nd,
    $(ucdp_ids c23 UInt16) AS gwno_loc, $(ucdp_ids c24 UInt8) AS region, c25 AS version
FROM file('$f', CSV, '$(ucdp_struct 25)')
SETTINGS input_format_csv_skip_first_lines = 1
SQL
    ;;
    ucdp_nonstate) cat <<SQL
SELECT
    toUInt32(c1) AS conflict_id, toUInt32(c2) AS dyad_id, toUInt8(c3) AS org,
    c4 AS side_a_name, c5 AS side_a_name_fulltext, c6 AS side_a_name_mothertongue,
    toUInt32(c7) AS side_a_id, $(ucdp_ids c8) AS side_a_components, c9 AS side_a_2nd, $(ucdp_ids c10 UInt16) AS gwno_a_2nd,
    c11 AS side_b_name, c12 AS side_b_name_fulltext, c13 AS side_b_name_mothertongue,
    toUInt32(c14) AS side_b_id, $(ucdp_ids c15) AS side_b_components, c16 AS side_b_2nd, $(ucdp_ids c17 UInt16) AS gwno_b_2nd,
    toDate32(c18) AS start_date, toUInt8(c19) AS start_prec, toDate32(c20) AS start_date2, toUInt8(c21) AS start_prec2,
    toUInt8(c22) AS ep_end, $(ucdp_opt c23 Date32) AS ep_end_date, $(ucdp_opt c24 UInt8) AS ep_end_prec,
    toUInt16(c25) AS year,
    toUInt32(c26) AS best_fatality_estimate, toUInt32(c27) AS low_fatality_estimate, toUInt32(c28) AS high_fatality_estimate,
    c29 AS location, $(ucdp_ids c30 UInt16) AS gwno_location, $(ucdp_ids c31 UInt8) AS region, c32 AS version
FROM file('$f', CSV, '$(ucdp_struct 32)')
SETTINGS input_format_csv_skip_first_lines = 1
SQL
    ;;
    ucdp_onesided) cat <<SQL
SELECT
    toUInt32(c1) AS conflict_id, toUInt32(c2) AS dyad_id, toUInt32(c3) AS actor_id, $(ucdp_ids c4) AS coalition_components,
    c5 AS actor_name, c6 AS actor_name_fulltext, c7 AS actor_name_mothertongue,
    toUInt16(c8) AS year,
    toUInt32(c9) AS best_fatality_estimate, toUInt32(c10) AS low_fatality_estimate, toUInt32(c11) AS high_fatality_estimate,
    CAST(c12, 'Bool') AS is_government_actor,
    c13 AS location, $(ucdp_ids c14 UInt16) AS gwno_location, $(ucdp_ids c15 UInt16) AS gwnoa,
    $(ucdp_ids c16 UInt8) AS region, c17 AS version
FROM file('$f', CSV, '$(ucdp_struct 17)')
SETTINGS input_format_csv_skip_first_lines = 1
SQL
    ;;
    ucdp_battle_deaths|ucdp_battle_deaths_conflict)
        local dyad="toUInt32(c2) AS dyad_id"
        [ "$t" = ucdp_battle_deaths ] || dyad="$(ucdp_ids c2) AS dyad_ids"
        cat <<SQL
SELECT
    toUInt32(c1) AS conflict_id, $dyad, c3 AS location_inc,
    c4 AS side_a, $(ucdp_ids c5) AS side_a_id, c6 AS side_a_2nd,
    c7 AS side_b, $(ucdp_ids c8) AS side_b_id, c9 AS side_b_2nd,
    toUInt8(c10) AS incompatibility, c11 AS territory_name, toUInt16(c12) AS year,
    toUInt32(c13) AS bd_best, toUInt32(c14) AS bd_low, toUInt32(c15) AS bd_high,
    toUInt8(c16) AS type_of_conflict, c17 AS battle_location,
    $(ucdp_ids c18 UInt16) AS gwno_a, $(ucdp_ids c19 UInt16) AS gwno_a_2nd,
    $(ucdp_ids c20 UInt16) AS gwno_b, $(ucdp_ids c21 UInt16) AS gwno_b_2nd,
    $(ucdp_ids c22 UInt16) AS gwno_loc, $(ucdp_ids c23 UInt16) AS gwno_battle,
    $(ucdp_ids c24 UInt8) AS region, c25 AS version
FROM file('$f', CSV, '$(ucdp_struct 25)')
SETTINGS input_format_csv_skip_first_lines = 1
SQL
    ;;
    ucdp_actors) cat <<SQL
SELECT
    toUInt32(c1) AS actor_id, c2 AS name_data, c3 AS name_orig, c4 AS name_orig_full, c5 AS name_orig_full_eng,
    CAST(c6, 'Bool') AS name_change, c7 AS new_name, c8 AS new_name_full_mother_tongue, c9 AS new_name_full_eng,
    toUInt8(c10) AS org, $(ucdp_ids c11) AS conflict_ids, $(ucdp_ids c12) AS dyad_ids,
    CAST(c13, 'Bool') AS primary_party,
    $(ucdp_ids c14) AS os_ids, CAST(c15, 'Bool') AS os_coalition, $(ucdp_ids c16) AS os_coalition_ids,
    $(ucdp_ids c17) AS ns_ids, CAST(c18, 'Bool') AS ns_coalition, $(ucdp_ids c19) AS ns_coalition_ids,
    CAST(c20, 'Bool') AS splinter, c21 AS name_prev, $(ucdp_ids c22) AS actor_id_prev,
    CAST(c23, 'Bool') AS split_temp, trimBoth(c24) AS name_split_temp, $(ucdp_ids c25) AS actor_id_split_temp,
    CAST(c26, 'Bool') AS alliance, c27 AS name_alliance, $(ucdp_ids c28) AS actor_id_alliance,
    CAST(c29, 'Bool') AS join_group, c30 AS group_name, $(ucdp_ids c31) AS actor_id_group,
    c32 AS location, $(ucdp_ids c33 UInt16) AS gwno_loc, $(ucdp_ids c34 UInt8) AS region, c35 AS version
FROM file('$f', CSV, '$(ucdp_struct 35)')
WHERE NOT (c1 = '' AND c2 = '' AND c35 = '')
SETTINGS input_format_csv_skip_first_lines = 1
SQL
    ;;
    *) die "no select for $t" ;;
    esac
}

# ucdp_candidate_select <files.tsv> - one SELECT over every candidate release. The files are
# grouped by shape and each group is read with one file() call and the skip and offset that shape
# needs - one subquery per file is 132 subqueries, which is past the length of an argument list.
# The release comes from the file name, exactly as ucdp_fetch_all derives it for the ledger.
ucdp_candidate_select() {
    local files="$1" t url csv bytes rel shape skip off sep="" dir list n
    declare -A groups=()
    while IFS=$'\t' read -r t url csv bytes rel; do
        [ "$t" = ucdp_ged_candidate ] || continue
        # 26.0.10 is the October 2026 release; 26.01.26.09 re-issues January to September 2026.
        [[ "$rel" =~ ^([0-9]+)\.0\.([0-9]+)$ ]] \
            || { [[ "$rel" =~ ^([0-9]+)\.01\.([0-9]+)\.([0-9]+)$ ]] && [ "${BASH_REMATCH[1]}" = "${BASH_REMATCH[2]}" ]; } \
            || die "candidate release $rel is neither monthly (yy.0.m) nor cumulative (yy.01.yy.mm)"
        [ -z "${dir:-}" ] || [ "$dir" = "$(dirname "$csv")" ] || die "candidate files are not in one directory"
        dir="$(dirname "$csv")"
        shape="$(ucdp_candidate_shape "$csv")"
        groups[$shape]+="${groups[$shape]:+,}$(basename "$csv")"
    done < "$files"
    for shape in "${!groups[@]}"; do
        case "$shape" in
            header) skip=1; off=0 ;;
            hash)   skip=1; off=1 ;;
            none)   skip=0; off=0 ;;
        esac
        list="${groups[$shape]}"
        n="$(tr ',' '\n' <<<"$list" | grep -c .)"
        # A one-element {a} is not a glob: the braces would be taken literally.
        [ "$n" = 1 ] || list="{$list}"
        printf '%s' "$sep"
        cat <<SQL
SELECT
    replaceAll(replaceRegexpOne(_file, '^GEDE[Vv]ent_v(.*)[.]csv\$', '\\\\1'), '_', '.') AS release,
    if(match(release, '^[0-9]+[.]0[.][0-9]+\$'), 'monthly', 'cumulative') AS release_kind,
    toDate(concat('20', splitByChar('.', release)[1], '-',
        leftPad(if(release_kind = 'monthly', splitByChar('.', release)[3], '1'), 2, '0'), '-01')) AS period_start,
    toLastDayOfMonth(toDate(concat('20', splitByChar('.', release)[1], '-',
        leftPad(splitByChar('.', release)[-1], 2, '0'), '-01'))) AS period_end,
$(ucdp_events_columns "$off")
FROM file('$dir/$list', CSV, '$(ucdp_struct $((49 + off)))')
SETTINGS input_format_csv_skip_first_lines = $skip
SQL
        sep=$'UNION ALL\n'
    done
}

# ucdp_run [force] - catalogue, fetch, and rebuild everything if the set of files changed.
ucdp_run() {
    local force="${1:-0}" src="$STATE_DIR/src" files t url csv bytes rel want have
    local now staging rows src_rows skip build
    mkdir -p "$src"
    ucdp_catalogue "$WORK_DIR"
    log "$(wc -l < "$WORK_DIR/catalogue.tsv") files on the downloads pages"
    ucdp_fetch_all "$WORK_DIR/catalogue.tsv" "$src"
    files="$src/files.tsv"

    want="$(cut -f2 "$files" | sort)"
    have="$(ch_query "SELECT url FROM \`$DB\`.ucdp_files
                      WHERE build = (SELECT max(build) FROM \`$DB\`.ucdp_files) ORDER BY url")"
    if [ "$force" != 1 ] && [ "$want" = "$(sort <<<"$have")" ]; then
        log "nothing new on the downloads pages"
        return 0
    fi

    # Header checks and source counts before anything is staged.
    : > "$WORK_DIR/counts.tsv"
    while IFS=$'\t' read -r t url csv bytes rel; do
        if [ "$t" = ucdp_ged_candidate ]; then
            case "$(ucdp_candidate_shape "$csv")" in none) skip=0 ;; *) skip=1 ;; esac
        else
            [ "$(ucdp_first_line "$csv")" = "$(ucdp_expected_header "$t")" ] \
                || die "$t: $(basename "$csv") has an unexpected header: $(ucdp_first_line "$csv" | cut -c1-300)"
            skip=1
        fi
        printf '%s\t%s\t%s\t%s\t%s\n' "$t" "$url" "$bytes" "$(ucdp_count_rows "$csv" "$skip")" "$rel" >> "$WORK_DIR/counts.tsv"
    done < "$files"

    now="$(date -u +%s)"
    for t in $(cut -f1 "$files" | sort -u); do
        staging="$(create_staging "$t")"
        if [ "$t" = ucdp_ged_candidate ]; then
            ucdp_candidate_select "$files" > "$WORK_DIR/candidate.sql"
            ch_insert_local "$staging" "$(cat "$WORK_DIR/candidate.sql")"
        else
            ch_insert_local "$staging" "$(ucdp_select "$t" "$(awk -F'\t' -v t="$t" '$1 == t {print $3}' "$files")")"
        fi
        rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$staging\`")"
        src_rows="$(awk -F'\t' -v t="$t" '$1 == t {s += $4} END {print s + 0}' "$WORK_DIR/counts.tsv")"
        [ "$rows" = "$src_rows" ] || die "$t: staged $rows rows but the source files hold $src_rows"
        log "$t: $rows rows staged, as the source states"
    done
    if [ "$(ch_query "SELECT count() = uniqExact(release, id) FROM \`$DB\`.ucdp_ged_candidate_staging")" != 1 ]; then
        die "a candidate release repeats an event id"
    fi
    [ "$(ch_query "SELECT count() = uniqExact(id) FROM \`$DB\`.ucdp_ged_staging")" = 1 ] || die "GED repeats an event id"

    for t in $(cut -f1 "$files" | sort -u); do
        replace_from_staging "$t" "${t}_staging"
    done
    build="$(date -u -d "@$now" '+%F %T')"
    awk -F'\t' -v b="$build" 'BEGIN {OFS = "\t"} {print b, $1, $2, $3, $4, $5}' "$WORK_DIR/counts.tsv" \
        | ch --query "INSERT INTO \`$DB\`.ucdp_files (build, table_name, url, bytes, source_rows, release) FORMAT TabSeparated"
    log "rebuilt $(cut -f1 "$files" | sort -u | wc -l) tables from $(wc -l < "$files") files"
}
