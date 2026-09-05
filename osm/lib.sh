OSM_PLANET="https://osm-pds.s3.amazonaws.com/planet/planet-latest.orc"
OSM_HISTORY="https://osm-pds.s3.amazonaws.com/planet-history/history-latest.orc"
osm_rebuild_nodes() {
    geo_rebuild osm_nodes "
        SELECT toUInt64(id) AS id, toFloat64(lat) AS lat, toFloat64(lon) AS lon, toDateTime(timestamp) AS timestamp, toUInt64(greatest(changeset, 0)) AS changeset,
               toUInt32(greatest(uid, 0)) AS uid, user, toUInt32(greatest(version, 0)) AS version, tags
        FROM s3('$OSM_PLANET', NOSIGN, 'ORC', 'id Int64, type LowCardinality(String), tags Map(String, String), lat Nullable(Decimal(9,7)), lon Nullable(Decimal(10,7)), changeset Int64, timestamp DateTime64(9), uid Int64, user String, version Int64')
        WHERE type = 'node' AND lat IS NOT NULL AND lon IS NOT NULL AND lat > -85.0511 AND lat < 85.0511
        SETTINGS $GEO_LOAD_SETTINGS, input_format_orc_filter_push_down = 1" osm_nodes_sample10 osm_nodes_sample100
}
osm_rebuild_history() {
    geo_rebuild osm_nodes_history "
        SELECT toUInt64(id) AS id, toFloat64(lat) AS lat, toFloat64(lon) AS lon, toDateTime(timestamp) AS timestamp, toUInt64(greatest(changeset, 0)) AS changeset,
               toUInt32(greatest(uid, 0)) AS uid, user, toUInt32(greatest(version, 0)) AS version, visible, tags
        FROM s3('$OSM_HISTORY', NOSIGN, 'ORC', 'id Int64, type LowCardinality(String), tags Map(String, String), lat Nullable(Decimal(9,7)), lon Nullable(Decimal(10,7)), changeset Int64, timestamp DateTime64(9), uid Int64, user String, version Int64, visible Bool')
        WHERE type = 'node' AND lat IS NOT NULL AND lon IS NOT NULL AND lat > -85.0511 AND lat < 85.0511
        SETTINGS $GEO_LOAD_SETTINGS, input_format_orc_filter_push_down = 1"
}
# The weekly export's Last-Modified header tells whether there is a new planet file.
osm_source_version() { curl -fsSI "$1" | grep -i '^last-modified:' | cut -d' ' -f2- | tr -d '\r'; }
