# Loads the historic (2006 .. last year) and the current-year datasets from NYC Open Data (Socrata).
# export.csv, not the old /api/views/<id>/rows.csv: Socrata retired that on 2026-12-22 and it answers
# 410 "feature_deprecated". The header and the values are the same.
HISTORIC="https://data.cityofnewyork.us/api/v3/views/qgea-i56i/export.csv"
CURRENT="https://data.cityofnewyork.us/api/v3/views/5uac-w243/export.csv"

nypd_load() {
    cd "$WORK_DIR"
    # The files are removed after loading and NYC Open Data renders them on request, so a re-run would
    # wait tens of minutes for bytes we already mirrored; fetch_raw takes them from the mirror instead.
    local d; d="$(date -u +%F)"
    fetch_raw "$HISTORIC" historic.csv "$(r2_raw_prefix "$d/historic.csv")"
    fetch_raw "$CURRENT" current.csv "$(r2_raw_prefix "$d/current.csv")"
    local s; s="$(create_staging nypd_complaints)"
    ch_insert_local "$s" "
        WITH (CMPLNT_FR_DT || ' ' || CMPLNT_FR_TM) AS CMPLNT_START, (CMPLNT_TO_DT || ' ' || CMPLNT_TO_TM) AS CMPLNT_END
        SELECT
            toString(CMPLNT_NUM) AS complaint_number,
            toUInt8OrZero(toString(ADDR_PCT_CD)) AS precinct,
            BORO_NM AS borough,
            parseDateTime64BestEffortOrZero(CMPLNT_START, 0, 'America/New_York') AS complaint_begin,
            parseDateTime64BestEffortOrZero(CMPLNT_END, 0, 'America/New_York') AS complaint_end,
            CRM_ATPT_CPTD_CD AS was_crime_completed,
            HADEVELOPT AS housing_authority,
            toUInt32OrZero(toString(HOUSING_PSA)) AS housing_level_code,
            toUInt8OrZero(toString(JURISDICTION_CODE)) AS jurisdiction_code,
            JURIS_DESC AS jurisdiction,
            toUInt16OrZero(toString(KY_CD)) AS offense_code,
            LAW_CAT_CD AS offense_level,
            LOC_OF_OCCUR_DESC AS location_descriptor,
            OFNS_DESC AS offense_description,
            PARKS_NM AS park_name,
            PATROL_BORO AS patrol_borough,
            toUInt16OrZero(toString(PD_CD)) AS PD_CD,
            PD_DESC,
            PREM_TYP_DESC AS location_type,
            toDate(parseDateTimeBestEffortOrZero(RPT_DT)) AS date_reported,
            STATION_NAME AS transit_station,
            SUSP_AGE_GROUP AS suspect_age_group,
            SUSP_RACE AS suspect_race,
            SUSP_SEX AS suspect_sex,
            toUInt8OrZero(toString(TRANSIT_DISTRICT)) AS transit_district,
            VIC_AGE_GROUP AS victim_age_group,
            VIC_RACE AS victim_race,
            VIC_SEX AS victim_sex,
            toUInt32OrZero(toString(X_COORD_CD)) AS NY_x_coordinate,
            toUInt32OrZero(toString(Y_COORD_CD)) AS NY_y_coordinate,
            toFloat64OrZero(toString(Latitude)) AS Latitude,
            toFloat64OrZero(toString(Longitude)) AS Longitude
        FROM file('{historic,current}.csv', CSVWithNames,
            'CMPLNT_NUM String, ADDR_PCT_CD String, BORO_NM String, CMPLNT_FR_DT String, CMPLNT_FR_TM String, CMPLNT_TO_DT String, CMPLNT_TO_TM String, CRM_ATPT_CPTD_CD String, HADEVELOPT String, HOUSING_PSA String, JURISDICTION_CODE String, JURIS_DESC String, KY_CD String, LAW_CAT_CD String, LOC_OF_OCCUR_DESC String, OFNS_DESC String, PARKS_NM String, PATROL_BORO String, PD_CD String, PD_DESC String, PREM_TYP_DESC String, RPT_DT String, STATION_NAME String, SUSP_AGE_GROUP String, SUSP_RACE String, SUSP_SEX String, TRANSIT_DISTRICT String, VIC_AGE_GROUP String, VIC_RACE String, VIC_SEX String, X_COORD_CD String, Y_COORD_CD String, Latitude String, Longitude String')
        WHERE date_reported != toDate(0)" \
        --input_format_skip_unknown_fields 1 --input_format_with_names_use_header 1 --input_format_csv_empty_as_default 1
    replace_from_staging nypd_complaints "$s"
    rm -f historic.csv current.csv
}
