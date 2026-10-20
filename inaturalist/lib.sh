INAT="https://inaturalist-open-data.s3.amazonaws.com"
inat_source_version() { curl -fsSI "$INAT/observations.csv.gz" | grep -i '^last-modified:' | cut -d' ' -f2- | tr -d '\r'; }
inat_rebuild() {
    # active is written 'true'/'false', not 't'/'f'. Comparing to 't' matched nothing, so all
    # 1,668,467 taxa would have been loaded inactive - 1,433,587 of them wrongly, and silently,
    # because a comparison that is simply always false raises nothing.
    full_load inaturalist_taxa "SELECT taxon_id, name, rank, rank_level, ancestry, active = 'true' AS active
        FROM s3('$INAT/taxa.csv.gz', NOSIGN, 'TSVWithNames', 'taxon_id UInt64, ancestry String, rank_level Int32, rank String, name String, active String', 'gzip')"
    geo_rebuild inaturalist_observations "
        SELECT toUUIDOrZero(o.observation_uuid) AS observation_uuid, o.latitude AS lat, o.longitude AS lon, toUInt32OrZero(o.positional_accuracy) AS positional_accuracy,
               toDate(ifNull(toDateOrNull(o.observed_on), toDate('1970-01-01'))) AS observed_on, o.taxon_id AS taxon_id,
               ifNull(t.name, '') AS name, ifNull(t.rank, '') AS rank, o.quality_grade AS quality_grade, o.observer_id AS observer_id
        FROM s3('$INAT/observations.csv.gz', NOSIGN, 'TSVWithNames',
                'observation_uuid String, observer_id UInt32, latitude Float64, longitude Float64, positional_accuracy String, taxon_id UInt32, quality_grade String, observed_on String, anomaly_score String', 'gzip') AS o
        LEFT JOIN \`$DB\`.inaturalist_taxa AS t ON toUInt64(o.taxon_id) = t.taxon_id
        WHERE o.latitude != 0 AND o.longitude != 0 AND o.latitude > -85.0511 AND o.latitude < 85.0511 AND o.longitude >= -180 AND o.longitude <= 180
        SETTINGS $GEO_LOAD_SETTINGS, join_use_nulls = 1"
}
