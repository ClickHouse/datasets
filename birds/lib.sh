# The eBird Observation Dataset (EOD) as published through GBIF.
#
# The Darwin Core archive the dataset used to be distributed as
# (hosted-datasets.gbif.org/eBird/<year>-eBird-dwca-1.0.zip) is gone - GBIF's registry still advertises it
# but the file is a 404 - so the observations come from the GBIF Open Data snapshot on AWS instead,
# filtered to eBird's dataset key. Same records, same monthly cadence, no account needed.
BIRDS_GBIF_BUCKET="https://gbif-open-data-us-east-1.s3.amazonaws.com"
BIRDS_EOD_KEY="4fa7b334-ce0d-4e88-aaae-2e0c138d049e"
BIRDS_BACKBONE="https://hosted-datasets.gbif.org/datasets/backbone/current/backbone.zip"
BIRDS_VERNACULAR_STRUCT="taxonID String, vernacularName String, language String, country String, countryCode String, sex String, lifeStage String, source String"

birds_latest_snapshot() {
    aws s3 ls --no-sign-request s3://gbif-open-data-us-east-1/occurrence/ \
        | awk '{print $2}' | tr -d / | grep -E '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' | sort | tail -n1
}

# Common names for every taxon of the GBIF backbone. The archive is a gigabyte and changes rarely, so
# it is only re-read when the local copy is out of date (fetch checks with HEAD).
birds_load_names() {
    local s
    cd "$WORK_DIR"
    fetch "$BIRDS_BACKBONE" backbone.zip
    s="$(create_staging birds_vernacular_names)"
    ch_insert_local "$s" "
        SELECT toUInt32OrZero(taxonID) AS taxonkey, language, vernacularName AS name, countryCode AS countrycode, source
        FROM file('backbone.zip :: VernacularName.tsv', TSVRaw, '$BIRDS_VERNACULAR_STRUCT')
        WHERE taxonkey != 0 AND vernacularName != ''"
    replace_from_staging birds_vernacular_names "$s"
    log "birds_vernacular_names: $(table_rows birds_vernacular_names) names"
}

# birds_rebuild <snapshot>: loads the observations and the 10% sample from one GBIF snapshot.
birds_rebuild() {
    local snap="$1"
    geo_rebuild birds "
        SELECT
            decimallatitude AS lat,
            decimallongitude AS lon,
            if(eventdate >= toDateTime64('1970-01-01', 3) AND eventdate <= now(), toDate(eventdate), toDate('1970-01-01')) AS date,
            toUInt32(ifNull(taxonkey, 0)) AS taxonkey,
            \"order\", family, genus, species, scientificname,
            ifNull(v.vernacularname, '') AS vernacularname,
            countrycode, ifNull(stateprovince, '') AS stateprovince, ifNull(locality, '') AS locality,
            toUInt32(greatest(0, ifNull(individualcount, 1))) AS individualcount,
            arrayStringConcat(arraySlice(recordedby, 1, 1)) AS recordedby,
            basisofrecord, ifNull(institutioncode, '') AS institutioncode,
            ifNull(collectioncode, '') AS collectioncode, ifNull(catalognumber, '') AS catalognumber,
            ifNull(occurrenceid, '') AS occurrenceid
        FROM s3('$BIRDS_GBIF_BUCKET/occurrence/$snap/occurrence.parquet/*', NOSIGN, 'Parquet')
        LEFT JOIN (
            SELECT taxonkey, any(name) AS vernacularname
            FROM \`$DB\`.birds_vernacular_names WHERE language = 'en' GROUP BY taxonkey
        ) AS v ON toUInt32(ifNull(taxonkey, 0)) = v.taxonkey
        WHERE datasetkey = '$BIRDS_EOD_KEY'
          AND decimallatitude IS NOT NULL AND decimallongitude IS NOT NULL
          AND decimallatitude > -85.0511 AND decimallatitude < 85.0511
          AND decimallongitude >= -180 AND decimallongitude <= 180
          AND occurrencestatus = 'PRESENT'
        SETTINGS $GEO_LOAD_SETTINGS, join_algorithm = 'parallel_hash'" birds_sample10
}
