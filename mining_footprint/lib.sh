# Global mining polygons: Maus et al. v1 (2020) and v2 (2022) from PANGAEA, and Tang & Werner
# (2023) from Zenodo. All three are versioned, DOI-registered releases that never change in
# place - a new version is a new DOI - so the populate is the whole job and there is no update.
#
# Maus ships GeoPackages (SQLite), which clickhouse-local reads directly; the geometry column is a
# GeoPackage blob, which is a short header followed by plain WKB. Tang & Werner ship a projected
# shapefile, which shp.py reads and inverts to WGS 84.
MF_UA="${MF_UA:-ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)}"
MF_V1_ZIP="https://store.pangaea.de/Publications/Maus-etal_2020/Global_mining.zip"
MF_V2_BASE="https://download.pangaea.de/dataset/942325/files"
MF_TW_BASE="https://zenodo.org/api/records/7894216/files"
MF_TW_NAME="74548_projected%20polygons"

mf_get() {  # mf_get <url> <dest>: polite, retrying, fails loudly
    local url="$1" dest="$2"
    [ -s "$dest" ] && { log "already downloaded: $(basename "$dest")"; return 0; }
    curl -fsSL --retry 5 --retry-delay 10 -A "$MF_UA" -o "$dest.part" "$url" \
        || die "could not download $url"
    mv -f "$dest.part" "$dest"
}

# mf_load_maus <staging polygons> <staging per-country> <maus_v1|maus_v2> <gpkg> <csv>
mf_load_maus() {
    local sp="$1" sc="$2" src="$3" gpkg="$4" csv="$5" layer n
    layer="$(ch_local --query "SELECT table_name FROM sqlite('$gpkg', 'gpkg_contents') WHERE data_type = 'features'")"
    [ "$layer" = mining_polygons ] || die "$gpkg: expected one feature table called mining_polygons, found '$layer'"
    n="$(ch_local --query "SELECT count() FROM sqlite('$gpkg', '$layer')")"
    log "$src: $n polygons in $(basename "$gpkg")"
    # The GeoPackage blob: 'GP', a version byte, a flags byte, a 4-byte SRS id, then an envelope
    # whose size the flags give (bits 1-3: none, 32, 48, 48 or 64 bytes), then WKB. Each row's
    # own flags are read rather than assuming one header length for the file.
    #
    # 3 is a WKB polygon and 6 a multipolygon; every row of both releases is a polygon today, and
    # the multipolygon branch is there so a re-cut file does not need a new loader. if() evaluates
    # both branches for every row, so each reader gets a harmless constant when the row is the
    # other shape - the trick eubucco and plateau use.
    ch_insert_local "$sp" "
        WITH wkb(readWKTPolygon('POLYGON((0 0,1 0,1 1,0 0))')) AS safe_poly,
             wkb(readWKTMultiPolygon('MULTIPOLYGON(((0 0,1 0,1 1,0 0)))')) AS safe_mp
        SELECT '$src' AS source,
               toUInt32(fid) AS feature_id,
               ifNull(ISO3_CODE, '') AS iso3,
               ifNull(COUNTRY_NAME, '') AS country,
               '' AS label,
               toFloat64(AREA) AS area_km2,
               if(t = 6, readWKBMultiPolygon(if(t = 6, w, safe_mp)),
                         [readWKBPolygon(if(t = 3, w, safe_poly))]) AS raw,
               -- Ring orientation, normalised to ClickHouse's: outer rings clockwise, holes
               -- counter-clockwise. v1 is drawn that way and v2 the other way round, every one
               -- of its 44,929 rings, which pointInPolygon does not care about and
               -- areaSpherical does - it returned minus the area for all of v2. A ring whose
               -- signed area has the wrong sign for its role is reversed.
               arrayMap(poly -> arrayMap((ring, i) -> if((areaSpherical([ring]) > 0) = (i = 1), ring, arrayReverse(ring)),
                                         poly, arrayEnumerate(poly)), raw) AS geom,
               (arrayMin(arrayMap(p -> p.1, geom[1][1])) + arrayMax(arrayMap(p -> p.1, geom[1][1]))) / 2 AS lon,
               (arrayMin(arrayMap(p -> p.2, geom[1][1])) + arrayMax(arrayMap(p -> p.2, geom[1][1]))) / 2 AS lat
        FROM (
            SELECT fid, ISO3_CODE, COUNTRY_NAME, AREA, w,
                   reinterpretAsUInt32(substring(w, 2, 4)) AS t
            FROM (
                SELECT fid, ISO3_CODE, COUNTRY_NAME, AREA,
                       substring(assumeNotNull(geom),
                                 9 + [0, 32, 48, 48, 64, 0, 0, 0][bitAnd(bitShiftRight(reinterpretAsUInt8(substring(assumeNotNull(geom), 4, 1)), 1), 7) + 1]) AS w
                FROM sqlite('$gpkg', '$layer')
                WHERE throwIf(geom IS NULL OR substring(geom, 1, 2) != 'GP', 'a row without a GeoPackage geometry') = 0
            )
            WHERE throwIf(reinterpretAsUInt8(substring(w, 1, 1)) != 1, 'big-endian WKB, which the type sniffing here does not read') = 0
        )
        WHERE throwIf(t NOT IN (3, 6), 'a feature that is neither a polygon nor a multipolygon') = 0" \
        || die "$src: the polygon insert failed"

    # The per-country summary, read positionally rather than by header name (see the CSVWithNames
    # trap in the loader notes): COUNTRY_NAME, ISO3_CODE, AREA, N_FEATURES.
    [ "$(head -1 "$csv" | tr -d '\r')" = "COUNTRY_NAME,ISO3_CODE,AREA,N_FEATURES" ] \
        || die "$csv: the header is not COUNTRY_NAME,ISO3_CODE,AREA,N_FEATURES"
    ch_insert_local "$sc" "
        SELECT '$src' AS source, c2 AS iso3, c1 AS country, toFloat64(c3) AS area_km2, toUInt32(c4) AS n_features
        FROM file('$csv', 'CSV', 'c1 String, c2 String, c3 String, c4 String')
        SETTINGS input_format_csv_skip_first_lines = 1" || die "$src: the per-country insert failed"
}

# mf_load_tang_werner <staging polygons> <dir>
mf_load_tang_werner() {
    local sp="$1" dir="$2" ext
    for ext in shp dbf prj; do mf_get "$MF_TW_BASE/$MF_TW_NAME.$ext/content" "$dir/tw.$ext"; done
    # The projection is the whole correctness of this branch; if the file ever ships in something
    # else, shp.py's inversion is wrong for all of it.
    grep -q 'Cylindrical_Equal_Area' "$dir/tw.prj" && grep -q 'Standard_Parallel_1",30' "$dir/tw.prj" \
        && grep -q 'WGS_1984' "$dir/tw.prj" \
        || die "tang_werner: the projection is not EASE-Grid (CEA, WGS 84, 30 degrees): $(cat "$dir/tw.prj")"
    python3 -I "$DATASET_DIR/shp.py" "$dir/tw.shp" "$dir/tw.dbf" 2>"$dir/tw.summary" \
        | ch --query "INSERT INTO \`$DB\`.\`$sp\` FORMAT JSONEachRow" \
        || die "tang_werner: the insert failed: $(head -c 300 "$dir/tw.summary")"
    log "tang_werner: $(cat "$dir/tw.summary")"
}

mf_run() {
    local d="$WORK_DIR/src" sp sc
    mkdir -p "$d/v1"
    mf_get "$MF_V1_ZIP" "$d/v1.zip"
    (cd "$d/v1" && unzip -oq ../v1.zip global_mining_polygons_v1.gpkg global_mining_area_per_country_v1.csv) \
        || die "v1.zip does not hold the expected files"
    mf_get "$MF_V2_BASE/global_mining_polygons_v2.gpkg" "$d/global_mining_polygons_v2.gpkg"
    mf_get "$MF_V2_BASE/global_mining_area_per_country_v2.csv" "$d/global_mining_area_per_country_v2.csv"

    sp="$(create_staging mining_polygons)"
    sc="$(create_staging mining_area_per_country)"
    mf_load_maus "$sp" "$sc" maus_v1 "$d/v1/global_mining_polygons_v1.gpkg" "$d/v1/global_mining_area_per_country_v1.csv"
    mf_load_maus "$sp" "$sc" maus_v2 "$d/global_mining_polygons_v2.gpkg" "$d/global_mining_area_per_country_v2.csv"
    if [ "${MF_SKIP_TANG_WERNER:-0}" = 1 ]; then
        warn "MF_SKIP_TANG_WERNER=1: tang_werner not loaded (smoke tests only)"
    else
        mf_load_tang_werner "$sp" "$d"
    fi

    # The source counts, before anything is swapped in. These are the numbers the DOIs state.
    local got
    got="$(ch_query "SELECT countIf(source = 'maus_v1') || ' ' || countIf(source = 'maus_v2') || ' ' || countIf(source = 'tang_werner') FROM \`$DB\`.\`$sp\`")"
    log "staged (maus_v1 maus_v2 tang_werner): $got"
    case "$got" in
        "21060 44929 74548") ;;
        "21060 44929 0") [ "${MF_SKIP_TANG_WERNER:-0}" = 1 ] || die "staged counts $got, expected 21060 44929 74548" ;;
        *) die "staged counts $got, expected 21060 44929 74548" ;;
    esac
    replace_from_staging mining_polygons "$sp"
    replace_from_staging mining_area_per_country "$sc"
}
