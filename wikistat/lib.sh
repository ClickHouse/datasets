WIKI_DUMPS="https://dumps.wikimedia.org/other/pageviews"
WIKI_MIRROR="https://clickhouse-public-datasets.s3.amazonaws.com/wikistat/original"
# SELECT that parses pageviews-YYYYMMDD-HHMMSS.gz lines: "project.subproject path hits bytes"
wikistat_select() { # $1 = table function
    cat <<SQL
WITH parseDateTimeBestEffort(extract(_file, 'pageviews-([0-9-]+)\\\\.gz\$')) AS time,
     splitByChar(' ', line) AS values,
     splitByChar('.', values[1]) AS projects
SELECT time, projects[1] AS project, projects[2] AS subproject, decodeURLComponent(values[2]) AS path, toUInt64OrZero(values[3]) AS hits
FROM $1
WHERE length(values) >= 3
SQL
}
# wikistat_load_hour <YYYY-MM-DD HH:00:00>: downloads one hourly file, mirrors it to R2, inserts it. Returns 2 if not yet published.
wikistat_load_hour() {
    local t="$1" name url
    name="$(sql_scalar "formatDateTime(toDateTime('$t'), 'pageviews-%Y%m%d-%H0000.gz')")"
    url="$(sql_scalar "formatDateTime(toDateTime('$t'), '$WIKI_DUMPS/%Y/%Y-%m/')")$name"
    url_exists "$url" || return 2
    fetch "$url" "$name"
    r2_upload "$name" "$(r2_raw_prefix "pageviews/$(sql_scalar "formatDateTime(toDateTime('$t'), '%Y/%Y-%m')")/$name")"
    ch_insert_local wikistat "$(wikistat_select "file('$name', LineAsString)")"
    rm -f "$name"
}
