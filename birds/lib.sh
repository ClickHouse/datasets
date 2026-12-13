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
# Taxon.tsv is 2.25 GB of 23 columns; only the first and the eighth are wanted, so the rest are
# named and discarded rather than counted out positionally in the query.
BIRDS_TAXON_STRUCT="taxonID String, datasetID String, parentNameUsageID String, acceptedNameUsageID String, originalNameUsageID String, scientificName String, scientificNameAuthorship String, canonicalName String, genericName String, specificEpithet String, infraspecificEpithet String, taxonRank String, nameAccordingTo String, namePublishedIn String, taxonomicStatus String, nomenclaturalStatus String, taxonRemarks String, kingdom String, phylum String, class String, \`order\` String, family String, genus String"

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
    # Joined to Taxon.tsv for the canonical name, because the taxon key cannot carry the join
    # any more - see birds_vernacular_names.sql. The name side is 1.5 million rows and the
    # taxon side nine million, so an ordinary hash join is the right shape; what makes it big
    # is reading 2.25 GB of TSV to keep two of its columns.
    ch_insert_local "$s" "
        SELECT t.canonicalName AS scientificname, v.taxonID AS taxonkey, v.language AS language,
               v.vernacularName AS name, v.countryCode AS countrycode, v.source AS source
        FROM file('backbone.zip :: VernacularName.tsv', TSVRaw, '$BIRDS_VERNACULAR_STRUCT') AS v
        INNER JOIN file('backbone.zip :: Taxon.tsv', TSVRaw, '$BIRDS_TAXON_STRUCT') AS t
            ON t.taxonID = v.taxonID
        WHERE v.vernacularName != '' AND t.canonicalName != ''" \
        --max_memory_usage 60000000000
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
            ifNull(o.taxonkey, '') AS taxonkey,
            \"order\", family, genus, species, scientificname,
            ifNull(v.vernacularname, '') AS vernacularname,
            countrycode, ifNull(stateprovince, '') AS stateprovince, ifNull(locality, '') AS locality,
            toUInt32(greatest(0, ifNull(individualcount, 1))) AS individualcount,
            arrayStringConcat(arraySlice(recordedby, 1, 1)) AS recordedby,
            basisofrecord, ifNull(institutioncode, '') AS institutioncode,
            ifNull(collectioncode, '') AS collectioncode, ifNull(catalognumber, '') AS catalognumber,
            ifNull(occurrenceid, '') AS occurrenceid
        -- Aliased o, and the taxon key qualified with it: a joined table function has to
        -- have an alias, ClickHouse answers ALIAS_REQUIRED otherwise, and once it has one a
        -- bare taxonkey is ambiguous because the vernacular-name side has one too.
        --
        -- This whole query is a double-quoted bash string, so it may contain neither a
        -- backtick nor a double quote: the first is command substitution and the second ends
        -- the string. Both have been tried. The escaped backticks around the database name
        -- below are the only ones here, and they are escaped for that reason.
        FROM s3('$BIRDS_GBIF_BUCKET/occurrence/$snap/occurrence.parquet/*', NOSIGN, 'Parquet') AS o
        LEFT JOIN (
            SELECT scientificname, any(name) AS vernacularname
            FROM \`$DB\`.birds_vernacular_names WHERE language = 'en' GROUP BY scientificname
        ) AS v ON ifNull(o.species, '') = v.scientificname
        WHERE datasetkey = '$BIRDS_EOD_KEY'
          AND decimallatitude IS NOT NULL AND decimallongitude IS NOT NULL
          AND decimallatitude > -85.0511 AND decimallatitude < 85.0511
          AND decimallongitude >= -180 AND decimallongitude <= 180
          AND occurrencestatus IN ('PRESENT', 'DETECTED')
        SETTINGS $GEO_LOAD_SETTINGS, join_algorithm = 'parallel_hash'" birds_sample10
}
