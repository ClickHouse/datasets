GBIF_BUCKET="https://gbif-open-data-us-east-1.s3.amazonaws.com"
gbif_latest_snapshot() { aws s3 ls --no-sign-request s3://gbif-open-data-us-east-1/occurrence/ | awk '{print $2}' | tr -d / | grep -E '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' | sort | tail -n1; }
gbif_rebuild() {
    local snap="$1"
    geo_rebuild gbif_occurrences "
        SELECT decimallatitude AS lat, decimallongitude AS lon,
               if(eventdate >= toDateTime64('1970-01-01', 3) AND eventdate <= now(), toDate(eventdate), toDate('1970-01-01')) AS eventdate,
               toUInt16(greatest(0, ifNull(year, 0))) AS year, kingdom, phylum, class, \"order\", family, genus, species, scientificname, taxonrank, basisofrecord, countrycode,
               toUInt32(greatest(0, ifNull(individualcount, 0))) AS individualcount, arrayStringConcat(arraySlice(recordedby, 1, 1)) AS recordedby, license
        FROM s3('$GBIF_BUCKET/occurrence/$snap/occurrence.parquet/*', NOSIGN, 'Parquet')
        WHERE decimallatitude IS NOT NULL AND decimallongitude IS NOT NULL AND decimallatitude > -85.0511 AND decimallatitude < 85.0511
          AND decimallongitude >= -180 AND decimallongitude <= 180 AND occurrencestatus IN ('PRESENT', 'DETECTED') AND license IN ('CC0_1_0', 'CC_BY_4_0')
        SETTINGS $GEO_LOAD_SETTINGS" gbif_occurrences_sample10
}
