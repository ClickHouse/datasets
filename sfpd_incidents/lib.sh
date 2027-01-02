# San Francisco police incident reports, from the city's open data portal (Socrata).
# The dataset was replaced in 2018 with a new schema, and both halves are still published.
# export.csv, not the old /api/views/<id>/rows.csv: Socrata retired that on 2026-12-22 and it answers
# 410 "feature_deprecated". The header and the values are the same.
SFPD_CURRENT="https://data.sfgov.org/api/v3/views/wg3w-h783/export.csv"    # 2018-05 onwards
SFPD_HISTORICAL="https://data.sfgov.org/api/v3/views/tmnf-yvry/export.csv" # 2003 to 2018-05

# Socrata's CSV export is not typed, so ClickHouse infers - and infers differently as the data changes:
# an id column of digits becomes Float64, a date column becomes Date, and then the casts below fail.
# Every column this loader touches is pinned to String and cast explicitly.
SFPD_CURRENT_HINTS="\`Row ID\` String, \`Incident Date\` String, \`Incident Time\` String,
    \`Incident Number\` String, \`Incident Code\` String, Latitude String, Longitude String"
SFPD_HISTORICAL_HINTS="PdId String, IncidntNum String, \`Incident Code\` String,
    Date String, Time String, X String, Y String"

# The two halves also write dates differently: the current one is 2025/10/31 with a separate 24-hour
# time, the historical one 03/03/2016 - month first, which is why it needs the US parser.

# sfpd_load <staging table>: both halves, normalised onto one schema.
sfpd_load() {
    local t="$1" d; d="$(today_utc)"
    cd "$WORK_DIR"
    fetch_raw "$SFPD_HISTORICAL" historical.csv "$(r2_raw_prefix "$d/historical.csv")"
    fetch_raw "$SFPD_CURRENT" current.csv "$(r2_raw_prefix "$d/current.csv")"

    ch_insert_local "$t" "
        SELECT
            parseDateTimeBestEffortOrZero(\`Incident Date\` || ' ' || \`Incident Time\`) AS time,
            \`Row ID\` AS incident_id,
            \`Incident Number\` AS incident_number,
            \`Incident Code\` AS incident_code,
            \`Incident Category\` AS category,
            \`Incident Subcategory\` AS subcategory,
            \`Incident Description\` AS description,
            Resolution AS resolution,
            \`Police District\` AS police_district,
            \`Analysis Neighborhood\` AS neighborhood,
            Intersection AS address,
            toFloat64OrZero(Latitude) AS lat,
            toFloat64OrZero(Longitude) AS lon,
            'current' AS era
        FROM file('current.csv', CSVWithNames)
        WHERE time != 0" --input_format_csv_empty_as_default 1 --schema_inference_make_columns_nullable 0 \
            --schema_inference_hints "$SFPD_CURRENT_HINTS"

    # The historical half keeps date and time in separate columns and calls everything something else.
    ch_insert_local "$t" "
        SELECT
            parseDateTimeBestEffortUSOrZero(Date || ' ' || Time) AS time,
            PdId AS incident_id,
            IncidntNum AS incident_number,
            \`Incident Code\` AS incident_code,
            Category AS category,
            '' AS subcategory,
            Descript AS description,
            Resolution AS resolution,
            PdDistrict AS police_district,
            '' AS neighborhood,
            Address AS address,
            toFloat64OrZero(Y) AS lat,
            toFloat64OrZero(X) AS lon,
            'historical' AS era
        FROM file('historical.csv', CSVWithNames)
        WHERE time != 0" --input_format_csv_empty_as_default 1 --schema_inference_make_columns_nullable 0 \
            --schema_inference_hints "$SFPD_HISTORICAL_HINTS"

    rm -f historical.csv current.csv
}
