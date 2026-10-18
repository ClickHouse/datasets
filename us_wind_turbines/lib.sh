# The US Wind Turbine Database (USWTDB).
# https://energy.usgs.gov/uswtdb/  -  public domain, USGS / Berkeley Lab / ACP.
#
# One 1.7 MB zip holding a single CSV of ~78,000 turbines, refreshed about quarterly. No
# credentials. Small enough that every load replaces the table whole, which is also the only
# correct way to take it: a release restates the whole database, including corrections to
# turbines recorded years ago and the removal of ones that turned out not to exist.
#
# THE FILE NAME CARRIES THE VERSION AND CHANGES EVERY RELEASE - uswtdb_V9_1_20260928.csv - so
# nothing here names it. The zip is unpacked and whatever single CSV it contains is loaded, with
# the version taken from the file name for the record.
#
# EVERY NUMERIC COLUMN IS OPTIONAL. 6-7% of turbines were confirmed from aerial imagery but
# never matched to a model, so manufacturer, capacity, hub height and rotor diameter are simply
# absent. They are read as strings and converted to NULL rather than 0, because a turbine of
# unknown size is not a turbine of no size and would drag every average down.

USWTDB_URL="${USWTDB_URL:-https://eerscmap.usgs.gov/uswtdb/assets/data/uswtdbCSV.zip}"

# The header this loader was written against, as a prefix. USWTDB adds columns between major
# versions; a rename or removal would silently empty a column, since CSVWithNames matches by
# name and a miss is not an error.
USWTDB_HEAD="case_id,faa_ors,faa_asn,usgs_pr_id,eia_id,t_state,t_county"

uswtdb_check_header() {
    local f="$1" got n
    n="$(awk -F, '{print NF}' <<<"$USWTDB_HEAD")"
    got="$(head -1 "$f" | tr -d '\r"' | cut -d, -f1-"$n")"
    [ "$got" = "$USWTDB_HEAD" ] || die "$(basename "$f"): header changed
  expected: $USWTDB_HEAD
  found:    $got"
}

# Read everything as String and convert explicitly. Inference on a column that is numeric for
# the first few thousand rows and empty afterwards commits to a type and then either fails or
# quietly nulls the rest.
uswtdb_select() {
    cat <<SQL
SELECT
    toUInt32OrZero(case_id) AS case_id,
    faa_ors, faa_asn,
    toUInt32OrZero(eia_id) AS eia_id,
    toUInt32OrZero(usgs_pr_id) AS usgs_pr_id,
    t_state AS state, t_county AS county, t_fips AS fips,
    p_name AS project_name,
    toUInt16OrZero(p_year) AS project_year,
    toUInt16OrZero(p_tnum) AS project_turbines,
    if(trim(p_cap) = '', NULL, toFloat64OrNull(p_cap)) AS project_capacity_mw,
    t_manu AS manufacturer, t_model AS model,
    if(trim(t_cap) = '', NULL, toUInt32OrNull(t_cap)) AS turbine_capacity_kw,
    if(trim(t_hh) = '', NULL, toFloat64OrNull(t_hh)) AS hub_height_m,
    if(trim(t_rd) = '', NULL, toFloat64OrNull(t_rd)) AS rotor_diameter_m,
    if(trim(t_rsa) = '', NULL, toFloat64OrNull(t_rsa)) AS rotor_swept_area_m2,
    if(trim(t_ttlh) = '', NULL, toFloat64OrNull(t_ttlh)) AS total_height_m,
    t_retrofit = '1' AS is_retrofit,
    toUInt16OrZero(t_retro_yr) AS retrofit_year,
    t_offshore = '1' AS is_offshore,
    toUInt8OrZero(t_conf_atr) AS attribute_confidence,
    toUInt8OrZero(t_conf_loc) AS location_confidence,
    -- The source writes this US-style, '1/4/2023', which parseDateTimeBestEffort reads as
    -- 4 January rather than as ambiguous. Explicit so the ambiguity is a decision, not a guess.
    if(trim(t_img_date) = '', NULL, parseDateTimeBestEffortUSOrNull(t_img_date)::Nullable(Date)) AS image_date,
    t_img_src AS image_source,
    toFloat64OrZero(xlong) AS longitude,
    toFloat64OrZero(ylat) AS latitude
FROM (
    SELECT * FROM file('\$1', CSVWithNames,
        'case_id String, faa_ors String, faa_asn String, usgs_pr_id String, eia_id String,
         t_state String, t_county String, t_fips String, p_name String, p_year String,
         p_tnum String, p_cap String, t_manu String, t_model String, t_cap String,
         t_hh String, t_rd String, t_rsa String, t_ttlh String, t_retrofit String,
         t_retro_yr String, t_offshore String, t_conf_atr String, t_conf_loc String,
         t_img_date String, t_img_src String, xlong String, ylat String')
    WHERE case_id != ''
)
SQL
}

uswtdb_load() {
    local csv="$1" s rows
    uswtdb_check_header "$csv"
    s="$(create_staging us_wind_turbines)"
    # shellcheck disable=SC2016
    ch_insert_local "$s" "$(uswtdb_select | sed "s|file('\$1'|file('$csv'|")" --max_memory_usage 8000000000 \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "the insert failed"; }
    rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$s\`")"
    [ "${rows:-0}" -gt 50000 ] \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "only $(printf "%'d" "${rows:-0}") turbines parsed; not replacing the table"; }
    replace_from_staging us_wind_turbines "$s"
    log "us_wind_turbines: $(printf "%'d" "$rows") turbines"
}
