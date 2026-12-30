# GM-SEUS: ground-mounted solar energy in the United States. https://doi.org/10.5281/zenodo.14827818
#
# One zip on Zenodo (1.8 GB) with eight GeoPackages, a new record for each release. A release redraws
# and renumbers everything, so every load replaces every table.
#
# A GeoPackage is SQLite, which clickhouse-local reads. The coordinates are in EPSG:6350, an Albers
# projection in metres, and are converted to longitude and latitude in SQL below; no GDAL is needed.
GMSEUS_CONCEPT="${GMSEUS_CONCEPT:-14827818}"   # Zenodo's id for "all versions"; redirects to the newest
GMSEUS_API="https://zenodo.org/api/records"

# gmseus_latest -> "<record id> <md5> <url>" of the newest release
gmseus_latest() {
    local json="$WORK_DIR/record.json"
    curl -fsSL --retry 5 --retry-delay 10 --max-time 120 -o "$json" "$GMSEUS_API/$GMSEUS_CONCEPT/versions/latest" \
        || die "could not read the newest release from Zenodo"
    ch_local --query "
        WITH arrayFirst(f -> JSONExtractString(f, 'key') = 'GMSEUS.zip', JSONExtractArrayRaw(j, 'files')) AS f
        SELECT JSONExtractUInt(j, 'id') || ' ' || replaceOne(JSONExtractString(f, 'checksum'), 'md5:', '')
               || ' https://zenodo.org/records/' || JSONExtractUInt(j, 'id') || '/files/GMSEUS.zip?download=1'
        FROM (SELECT * FROM file('$json', RawBLOB, 'j String'))
        WHERE throwIf(f = '', 'the newest record has no GMSEUS.zip') = 0" --output-format TSVRaw
}

# The inverse of the ellipsoidal Albers equal-area projection (Snyder 1987, eq. 14-8 to 14-11 and the
# series 3-18) for GRS 80, parallels 29.5 and 45.5, origin 23 N 96 W. Checked against the forward
# formula over the contiguous US: within 2 mm. NAD83 is taken as WGS 84, a difference of 1 to 2 m.
GMSEUS_INVERSE="
    0.6029027690657601 AS al_n, 1.3491820315609704 AS al_c, 9928937.004248781 AS al_rho0,
    1.9955310874809387 AS al_qp, 0.006694380022900787 AS e2,
    b -> degrees(b + (e2/3 + 31*pow(e2,2)/180 + 517*pow(e2,3)/5040) * sin(2*b)
                   + (23*pow(e2,2)/360 + 251*pow(e2,3)/3780) * sin(4*b) + 761*pow(e2,3)/45360 * sin(6*b)) AS al_lat,
    p -> (round(-96 + degrees(atan2(p.1, al_rho0 - p.2) / al_n), 7),
          round(al_lat(asin((al_c - (p.1*p.1 + pow(al_rho0 - p.2, 2)) * pow(al_n / 6378137, 2)) / al_n / al_qp)), 7)) AS al_inverse"

# gmseus_layer <name>: the sqlite() call that reads a layer, once its coordinate system is checked.
gmseus_layer() {
    local f layer srs
    f="$(ls "$GMSEUS_DIR"/GMSEUS_"$1"_v*.gpkg 2>/dev/null)"
    [ -f "$f" ] || die "expected exactly one GMSEUS_$1_v*.gpkg, found: '$f'"
    layer="$(ch_local --query "SELECT table_name || ' ' || srs_id FROM sqlite('$f', 'gpkg_contents')")"
    srs="${layer##* }"; layer="${layer% *}"
    [ "$srs" = 6350 ] || die "$1: the coordinate system is EPSG:$srs, not 6350; the conversion here would be wrong"
    echo "sqlite('$f', '$layer')"
}

# gmseus_insert <staging> <layer> <columns> [bbox]
# With `bbox`, longitude and latitude are the centre of the shape's bounding box. The blob is 'GP', a
# version, a flags byte (3: little-endian, 32-byte envelope), an SRS id and the envelope, then WKB.
gmseus_insert() {
    local s="$1" layer="$2" cols="$3" centre="" src want got before
    src="$(gmseus_layer "$layer")" || exit 1
    [ "${4:-}" != bbox ] || centre=",
        arrayFlatten(arrayMap(poly -> poly[1], geometry)) AS outer_points,
        (arrayMin(p -> p.1, outer_points) + arrayMax(p -> p.1, outer_points)) / 2 AS longitude,
        (arrayMin(p -> p.2, outer_points) + arrayMax(p -> p.2, outer_points)) / 2 AS latitude"
    before="$(table_rows "$s")"
    ch_insert_local "$s" "
        SELECT * EXCEPT ('^outer_points\$') FROM (
        WITH $GMSEUS_INVERSE
        SELECT $cols,
            arrayMap(poly -> arrayMap(ring -> arrayMap(p -> al_inverse(p), ring), poly),
                     readWKBMultiPolygon(substring(assumeNotNull(geom), 41))) AS geometry$centre
        FROM $src
        WHERE throwIf(ifNull(substring(geom, 1, 4), '') != 'GP\\x00\\x03', 'not a GeoPackage geometry with a 2D envelope') = 0)" \
        || die "$layer: the insert failed"
    want="$(ch_local --query "SELECT count() FROM $src")"
    got=$(( $(table_rows "$s") - before ))
    [ "$got" = "$want" ] || die "$layer: $want features in the file, $got loaded"
    log "$layer: $got rows"
}

gmseus_num() { echo "nullIf(toFloat64($1), -9999)"; }

# The columns projects and arrays have in common.
gmseus_attributes() {
    cat <<SQL
        Source AS source, sourceConf AS source_confidence, nativeID AS native_id,
        arrayArea AS array_area_m2, totRowArea AS panel_row_area_m2, numRow AS panel_rows,
        toUInt32($(gmseus_num numMod)) AS modules, instYr AS install_year,
        capMWDC AS capacity_mw_dc, capMWDCest AS capacity_mw_dc_estimated,
        capMWAC AS capacity_mw_ac, capMWACest AS capacity_mw_ac_estimated,
        modType AS module_type, modConfig AS module_config, $(gmseus_num effInit) AS initial_efficiency,
        GCR1 AS ground_cover_ratio_area, GCR2 AS ground_cover_ratio_pitch, mount,
        $(gmseus_num tilt) AS tilt_deg, $(gmseus_num tiltEst) AS tilt_estimated_deg,
        $(gmseus_num avgAzimuth) AS row_azimuth_deg, $(gmseus_num avgLength) AS row_length_m,
        $(gmseus_num avgWidth) AS row_width_m, $(gmseus_num avgSpace) AS row_spacing_m,
        grndCvr AS ground_cover,
        transform(assumeNotNull(STATEFP),
            ['01','04','05','06','08','09','10','11','12','13','16','17','18','19','20','21','22','23','24','25','26','27','28','29','30',
             '31','32','33','34','35','36','37','38','39','40','41','42','44','45','46','47','48','49','50','51','53','54','55','56'],
            ['AL','AZ','AR','CA','CO','CT','DE','DC','FL','GA','ID','IL','IN','IA','KS','KY','LA','ME','MD','MA','MI','MN','MS','MO','MT',
             'NE','NV','NH','NJ','NM','NY','NC','ND','OH','OK','OR','PA','RI','SC','SD','TN','TX','UT','VT','VA','WA','WV','WI','WY'],
            '') AS state,
        STATEFP || COUNTYFP AS county_fips, version, longitude, latitude
SQL
}

GMSEUS_TABLES="gmseus_projects gmseus_arrays gmseus_panel_rows gmseus_inverters gmseus_naip_arrays gmseus_naip_panel_rows gmseus_exclusions"

# gmseus_load <dir with the .gpkg files>: every layer into staging, then all tables swapped.
gmseus_load() {
    GMSEUS_DIR="$1"
    local t src new old
    for t in $GMSEUS_TABLES; do create_staging "$t" >/dev/null; done

    gmseus_insert gmseus_projects_staging Projects "
        projectID AS project_id, ifNull(name, '') AS name, numArray AS arrays, numInvert AS inverters,
        projArea AS project_area_m2, storage, ifNull(storTech, '') AS storage_technology,
        $(gmseus_num storMW) AS storage_mw, $(gmseus_num storMWh) AS storage_mwh,
        toUInt16($(gmseus_num storInstYr)) AS storage_install_year, $(gmseus_attributes)"
    gmseus_insert gmseus_arrays_staging Arrays "
        arrayID AS array_id, projectID AS project_id, newBound = 1 AS boundary_from_rows,
        toUInt16($(gmseus_num instYrEst)) AS install_year_estimated, $(gmseus_attributes)"
    gmseus_insert gmseus_panel_rows_staging PanelRows "
        panelID AS panel_id, arrayID AS array_id, Source AS source, rowArea AS area_m2, rowWidth AS width_m,
        rowLength AS length_m, rowAzimuth AS azimuth_deg, rowMount AS mount,
        $(gmseus_num rowSpace) AS spacing_m, version" bbox
    gmseus_insert gmseus_naip_arrays_staging NAIP_Arrays "
        tmpArrID AS tmp_array_id, numPanels AS panel_rows, pnlArea AS panel_row_area_m2,
        arrayArea AS array_area_m2, PmArRatio AS perimeter_area_ratio, Source AS source, version" bbox
    gmseus_insert gmseus_naip_panel_rows_staging NAIP_PanelRows "
        panelID AS panel_id, tmpArrID AS tmp_array_id, nativeID AS native_id, Source AS source,
        toDate(replaceAll(substring(assumeNotNull(naipDate), 1, 10), '/', '-')) AS image_date,
        pnlNum AS rows_before_qc, area AS area_m2, mount, azimuth AS azimuth_deg,
        shortEdge AS short_edge_m, longEdge AS long_edge_m, lengthRatio AS length_ratio,
        perimeter AS perimeter_m, PmArRatio AS perimeter_area_ratio, compactness,
        areaRatio AS bbox_area_ratio, QAQC AS failed_checks, version" bbox
    gmseus_insert gmseus_exclusions_staging RooftopArrays \
        "'rooftop' AS kind, fid AS feature_id, Source AS source, version" bbox
    gmseus_insert gmseus_exclusions_staging CommissionErrorArrays \
        "'commission_error' AS kind, fid AS feature_id, Source AS source, version" bbox

    # The inverters are points: no envelope, so WKB starts at byte 9. SQLite's rules give a column
    # declared POINT the type INTEGER, because the name contains "INT", and sqlite() would read the
    # geometry as a number. A table with declared columns reads it as the bytes it is.
    src="$(gmseus_layer Inverters)" || exit 1
    ch_insert_local gmseus_inverters_staging "
        CREATE TABLE inverters
            (geom Nullable(String), inverterID UInt32, projectID UInt32, Source String, invType String, version String)
            ENGINE = SQLite(${src#sqlite(};
        WITH $GMSEUS_INVERSE, al_inverse(readWKBPoint(substring(assumeNotNull(geom), 9))) AS point
        SELECT inverterID AS inverter_id, projectID AS project_id, Source AS source,
               invType AS inverter_type, version, point.1 AS longitude, point.2 AS latitude
        FROM inverters
        WHERE throwIf(ifNull(substring(geom, 1, 4), '') != 'GP\\x00\\x01', 'not a GeoPackage point without an envelope') = 0" \
        || die "Inverters: the insert failed"
    [ "$(table_rows gmseus_inverters_staging)" = "$(ch_local --query "SELECT count() FROM $src")" ] \
        || die "Inverters: not every row was loaded"

    # Nothing is swapped until every table is complete, and never a table that shrank by half.
    for t in $GMSEUS_TABLES; do
        new="$(table_rows "${t}_staging")"; old="$(table_rows "$t")"
        [ "$new" -gt 0 ] && [ "$new" -ge $((old / 2)) ] || die "$t: $new rows staged against $old live; not swapping"
    done
    for t in $GMSEUS_TABLES; do replace_from_staging "$t"; done
}

# gmseus_run: loads the newest release unless it is the one already loaded.
gmseus_run() {
    local id md5 url zip="$WORK_DIR/GMSEUS.zip" dir="$WORK_DIR/gpkg" latest
    latest="$(gmseus_latest)"
    read -r id md5 url <<<"$latest"
    [[ "$id" =~ ^[0-9]+$ && "$md5" =~ ^[0-9a-f]{32}$ ]] || die "unexpected answer from Zenodo: '$latest'"
    if [ "$(state_get release)" = "$id" ] && [ "${GMSEUS_FORCE:-0}" != 1 ] && [ "$(table_rows gmseus_projects)" -gt 0 ]; then
        log "release $id is already loaded"; return 0
    fi
    log "loading release $id"
    if [ ! -s "$zip" ] || [ "$(md5sum "$zip" | cut -d' ' -f1)" != "$md5" ]; then
        rm -f "$zip"
        fetch "$url" "$zip" || die "could not download $url"
        [ "$(md5sum "$zip" | cut -d' ' -f1)" = "$md5" ] || die "the download does not match Zenodo's MD5"
    fi
    rm -rf "$dir"; mkdir -p "$dir"
    unzip -oq -j "$zip" '*.gpkg' -d "$dir" || die "could not unpack the release"
    gmseus_load "$dir"
    state_set release "$id"
    rm -rf "$dir" "$zip"
    log "done: $(table_rows gmseus_projects) projects, $(table_rows gmseus_panel_rows) panel rows"
}
