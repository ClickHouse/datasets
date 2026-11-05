# The ONS Postcode Directory (ONSPD): every UK postcode, with coordinates and forty geographies.
# https://geoportal.statistics.gov.uk/  -  Open Government Licence v3.
#
# One 254 MB zip holding a 1.5 GB CSV of 2.73 million postcodes. No credentials. Published
# quarterly (February, May, August, November), each release a complete restatement, so every
# load replaces the table whole.
#
# The column names change every release and that is the hard part.
#
# ONS puts the vintage of each boundary set into its column name. Between May 2026 and August
# 2026 seven columns were renamed - cty25cd to cty26cd, lad25cd to lad26cd, wd25cd to wd26cd,
# ctry25cd, parncp25cd, rgn25cd likewise - and two new ones appeared, taking the file from 53
# columns to 55. A loader naming its source columns would break on every quarterly release, and
# would break silently in the worst case: ClickHouse's CSVWithNames matches by name and a name
# that does not match is not an error, it is an empty column.
#
# So nothing here names a source column. ONSPD_COLUMNS below maps each stable column of the
# table to a POSIX regex, the header of the actual file is read at load time, and each pattern
# is resolved against it. A pattern that matches nothing fails the load if the column is
# required and yields an empty column if it is optional; a pattern that matches two columns
# always fails, because that means the pattern has become ambiguous and the wrong one might be
# picked. Source columns that match no pattern are logged, so a genuinely new geography shows up
# as a line in the log rather than as silence.
#
# The spec is pipe-separated, so a pattern may not contain a '|' inside a group: write
# alternatives as extra fields instead ('^itl[0-9]*cd$|^nuts[0-9]*cd$'), which is what the
# parser expects anyway. A '|' inside parentheses splits the line and produces two invalid
# regexes, which fails loudly but confusingly.
#
# Where a year is meaningful it stays in the name. The 2001, 2011 and 2021 output areas are
# different partitions of the country that coexist in the same file, and the deprivation indices
# for 2020 and 2025 are not comparable; those patterns are anchored to their year.

ONSPD_SEARCH="${ONSPD_SEARCH:-https://www.arcgis.com/sharing/rest/search}"
ONSPD_ITEM_DATA="${ONSPD_ITEM_DATA:-https://www.arcgis.com/sharing/rest/content/items}"

# target column | required(1/0) | regex matching the source column
#
# Required means the table is not worth publishing without it. Everything else is best-effort:
# ONS drops and adds the minor geographies freely and a missing one should not stop the load.
ONSPD_COLUMNS='
postcode|1|^pcds$
postcode7|1|^pcd7?$
postcode8|0|^pcd8$
introduced|1|^dointr$
terminated|1|^doterm$
latitude|1|^lat$
longitude|1|^long$
easting|1|^(os)?east1?m?$
northing|1|^(os)?n[or]*th1?m?$
grid_quality|1|^(os)?gr?i?d?ind$
user_type|0|^usertype$|^usrtypind$
country_code|1|^ctry[0-9]*cd$
region_code|1|^rgn[0-9]*cd$
county_code|0|^cty[0-9]*cd$
county_electoral_division|0|^ced[0-9]*cd$
local_authority_code|1|^lad[0-9]*cd$
ward_code|1|^wd[0-9]*cd$
parish_code|0|^parncp[0-9]*cd$
constituency_code|1|^pcon[0-9]*cd$
european_electoral_region|0|^eer[0-9]*cd$
travel_to_work_area|0|^ttwa[0-9]*cd$
itl_code|0|^itl[0-9]*cd$|^nuts[0-9]*cd$
built_up_area_code|0|^bua[0-9]*cd$
national_park_code|0|^npark[0-9]*cd$
police_force_area_code|0|^pfa[0-9]*cd$
lep_code_1|0|^lep[0-9]*cd1$
lep_code_2|0|^lep[0-9]*cd2$
health_authority_code|0|^hlth[0-9]*cd$
nhs_region_code|0|^nhser[0-9]*cd$
sub_icb_location_code|0|^sicbl[0-9]*cd$|^ccg[0-9]*cd$
icb_code|0|^icb[0-9]*cd$
cancer_alliance_code|0|^cal[0-9]*cd$
primary_care_org|0|^pco[0-9]*cd$
output_area_2001|0|^oa01cd$
lsoa_2001|0|^lsoa01cd$
msoa_2001|0|^msoa01cd$
output_area_2011|0|^oa11cd$
lsoa_2011|0|^lsoa11cd$
msoa_2011|0|^msoa11cd$
workplace_zone_2011|0|^wz11cd$
output_area_2021|1|^oa21cd$
lsoa_2021|1|^lsoa21cd$
msoa_2021|1|^msoa21cd$
rural_urban_2001|0|^ruc01ind$
rural_urban_2011|0|^ruc11ind$
rural_urban_2021|0|^ruc21ind$
oac_2001|0|^oac01ind$
oac_2011|0|^oac11ind$
oac_2021|0|^oac21ind$
imd_rank_2020|0|^imd20ind$
imd_rank_2025|0|^imd25ind$
standard_statistical_region|0|^ssr[0-9]*cd$
learning_skills_council|0|^educ[0-9]*cd$
statistical_ward_2005|0|^wdstl[0-9]*cd$
census_area_stats_ward_2003|0|^wdcas[0-9]*cd$
'

# The columns that must come out as numbers or dates rather than strings.
onspd_cast() {
    case "$1" in
        # YYYYMM in the source. Empty doterm means the postcode is still in use.
        introduced) printf "toDate(parseDateTimeBestEffortOrNull(concat(%s, '01')))" "$2" ;;
        terminated) printf "if(trim(%s) = '', NULL, toDate(parseDateTimeBestEffortOrNull(concat(%s, '01'))))" "$2" "$2" ;;
        # ONS writes latitude 99.999999 and longitude 0 for a postcode with no grid reference.
        # Left alone that is a coordinate near the North Pole, and it is 24,265 rows.
        latitude)   printf "if(toFloat64OrNull(%s) > 90 OR toFloat64OrNull(%s) < -90, NULL, toFloat64OrNull(%s))" "$2" "$2" "$2" ;;
        longitude)  printf "if(toFloat64OrNull(%s) IS NULL OR abs(toFloat64OrNull(%s)) > 180, NULL, toFloat64OrNull(%s))" "$2" "$2" "$2" ;;
        easting|northing|imd_rank_2020|imd_rank_2025) printf "toUInt32OrZero(%s)" "$2" ;;
        grid_quality|user_type) printf "toUInt8OrZero(%s)" "$2" ;;
        *) printf '%s' "$2" ;;
    esac
}

# onspd_latest - prints "<item id> <title>" for the newest ONS Postcode Directory on the portal.
#
# Resolved rather than hardcoded, because the item id is new every quarter. The search is
# restricted to the ONS account and to CSV collections, and the newest by creation date wins.
onspd_latest() {
    curl -sS --fail --max-time 120 \
        "$ONSPD_SEARCH?q=%22ONS%20Postcode%20Directory%22%20owner%3AONSGeography_data&f=json&num=25&sortField=created&sortOrder=desc" \
    | python3 -c '
import json, sys, re
d = json.load(sys.stdin)
for r in d.get("results", []):
    t = r.get("title", "")
    if r.get("type") == "CSV Collection" and re.match(r"^ONS Postcode Directory \(\w+ \d{4}\)$", t):
        print(r["id"], t); break
else:
    sys.exit("no ONS Postcode Directory CSV collection found in the search results")
'
}

# onspd_resolve <header csv> - prints "target<TAB>source" for every column that matched.
#
# Dies on a required pattern that matches nothing, and on any pattern matching more than one
# column: an ambiguous pattern would silently pick whichever came first.
onspd_resolve() {
    local header="$1"
    python3 - "$header" <<'PY'
import re, sys, os
header = [h.strip().strip('"').lower() for h in sys.argv[1].split(',')]
spec = os.environ['ONSPD_COLUMNS'].strip().splitlines()
used, missing_required = set(), []
for line in spec:
    target, required, *pats = line.split('|')
    hits = [h for h in header if any(re.match(p, h) for p in pats)]
    if len(hits) > 1:
        sys.exit(f"{target}: pattern {pats} matches {len(hits)} columns ({', '.join(hits)}) - it has become ambiguous")
    if not hits:
        if required == '1':
            missing_required.append(f"{target} (looked for {' or '.join(pats)})")
        continue
    used.add(hits[0])
    print(f"{target}\t{hits[0]}")
if missing_required:
    sys.exit("required columns not found in this release:\n  " + "\n  ".join(missing_required))
unmatched = [h for h in header if h not in used and h]
if unmatched:
    print("UNMATCHED\t" + ",".join(unmatched))
PY
}

# onspd_select <csv> <resolved tsv> - the SELECT, built from the resolution.
#
# The structure names only the source columns that were resolved, and reads every one as a
# String. Inference is not an option on a file this wide whose columns change: a code column
# that happens to be all digits in the first chunk becomes a number and loses its leading zeros.
onspd_select() {
    local csv="$1" resolved="$2" release="$3" structure="" projection="" target source expr
    while IFS=$'\t' read -r target source; do
        [ "$target" = UNMATCHED ] && continue
        [ -n "$target" ] || continue
        structure+="${structure:+, }\`$source\` String"
        expr="$(onspd_cast "$target" "\`$source\`")"
        projection+="${projection:+,
    }$expr AS \`$target\`"
    done < "$resolved"
    # Columns the table has but this release does not: emitted as empty so the shape is stable.
    local t r
    while IFS='|' read -r t r _; do
        [ -n "$t" ] || continue
        grep -qP "^\Q$t\E\t" "$resolved" && continue
        case "$t" in
            easting|northing|imd_rank_2020|imd_rank_2025) projection+=",
    toUInt32(0) AS \`$t\`" ;;
            grid_quality|user_type) projection+=",
    toUInt8(0) AS \`$t\`" ;;
            *) projection+=",
    '' AS \`$t\`" ;;
        esac
    done <<<"$(printf '%s' "$ONSPD_COLUMNS" | sed '/^$/d')"
    cat <<SQL
SELECT
    $projection,
    '$release' AS \`release\`
FROM file('$csv', CSVWithNames, '$structure')
WHERE \`$(grep -P '^postcode\t' "$resolved" | cut -f2)\` != ''
SQL
}

# onspd_load <csv> <release>
onspd_load() {
    local csv="$1" release="$2" header resolved s rows unmatched
    header="$(head -1 "$csv" | tr -d '\r')"
    resolved="$WORK_DIR/resolved.tsv"
    ONSPD_COLUMNS="$ONSPD_COLUMNS" onspd_resolve "$header" > "$resolved" || die "could not map this release's columns"
    unmatched="$(grep -P '^UNMATCHED\t' "$resolved" | cut -f2 || true)"
    [ -z "$unmatched" ] || warn "columns in this release that nothing maps to (add a pattern if they matter): $unmatched"
    grep -vP '^UNMATCHED\t' "$resolved" > "$resolved.clean" && mv "$resolved.clean" "$resolved"
    log "release $release: $(wc -l < "$resolved") of $(awk -F, '{print NF}' <<<"$header") source columns mapped"

    s="$(create_staging uk_postcodes)"
    ch_insert_local "$s" "$(onspd_select "$csv" "$resolved" "$release")" --max_memory_usage 20000000000 \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "the insert failed"; }
    rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$s\`")"
    [ "${rows:-0}" -gt 2000000 ] \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "only $(printf "%'d" "${rows:-0}") postcodes parsed; not replacing the table"; }
    replace_from_staging uk_postcodes "$s"
    log "uk_postcodes: $(printf "%'d" "$rows") postcodes from release $release"
}
