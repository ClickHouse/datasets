INAT="https://inaturalist-open-data.s3.amazonaws.com"
inat_source_version() { curl -fsSI "$INAT/observations.csv.gz" | grep -i '^last-modified:' | cut -d' ' -f2- | tr -d '\r'; }
inat_rebuild() {
    # active is written 'true'/'false', not 't'/'f'. Comparing to 't' matched nothing, so all
    # 1,668,467 taxa would have been loaded inactive - 1,433,587 of them wrongly, and silently,
    # because a comparison that is simply always false raises nothing.
    # rank_level is read as text and converted, for two reasons the file supplies: it is
    # fractional for the ranks iNaturalist wedged between the integer ones - zoosubsection is
    # 33.5, parvorder 34.5 - and it is *empty* for the ranks it has not placed on the ladder at
    # all, such as supersect. A numeric read fails on the first of each, which is at least loud.
    full_load inaturalist_taxa "SELECT taxon_id, name, rank, toFloat32OrZero(rank_level) AS rank_level,
               ancestry, active = 'true' AS active
        FROM s3('$INAT/taxa.csv.gz', NOSIGN, 'TSVWithNames', 'taxon_id UInt64, ancestry String, rank_level String, rank String, name String, active String', 'gzip')"
    geo_rebuild inaturalist_observations "
        -- Every numeric column is read as text and converted. The export leaves latitude,
        -- longitude, observer_id and taxon_id *empty* on some rows - an observation whose
        -- location was never given, or whose taxon was withdrawn - and a Float64 or UInt32 in
        -- the read structure fails on the first one: 'Cannot read floating point value here'.
        -- The WHERE below already discards the ones with no coordinates.
        SELECT toUUIDOrZero(o.observation_uuid) AS observation_uuid,
               toFloat64OrZero(o.latitude) AS lat, toFloat64OrZero(o.longitude) AS lon,
               toUInt32OrZero(o.positional_accuracy) AS positional_accuracy,
               toDate(ifNull(toDateOrNull(o.observed_on), toDate('1970-01-01'))) AS observed_on,
               toUInt32OrZero(o.taxon_id) AS taxon_id,
               ifNull(t.name, '') AS name, ifNull(t.rank, '') AS rank,
               o.quality_grade AS quality_grade, toUInt32OrZero(o.observer_id) AS observer_id
        FROM s3('$INAT/observations.csv.gz', NOSIGN, 'TSVWithNames',
                'observation_uuid String, observer_id String, latitude String, longitude String, positional_accuracy String, taxon_id String, quality_grade String, observed_on String, anomaly_score String', 'gzip') AS o
        LEFT JOIN \`$DB\`.inaturalist_taxa AS t ON toUInt64OrZero(o.taxon_id) = t.taxon_id
        WHERE lat != 0 AND lon != 0 AND lat > -85.0511 AND lat < 85.0511 AND lon >= -180 AND lon <= 180
        SETTINGS $GEO_LOAD_SETTINGS, join_use_nulls = 1"
}
