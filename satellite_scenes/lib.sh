# satellite_scenes: the scene catalogs of the archives watched.earth searches - Sentinel-2 L2A,
# Landsat Collection 2 Level-2 and Sentinel-1 (GRD and RTC) - from Microsoft Planetary Computer's
# GeoParquet exports of its STAC API.
#
# Planetary Computer publishes each collection as `pcstacitems/items/<collection>.parquet/`, one
# file per month (per year for old Landsat), refreshed weekly. The container needs a SAS token, and
# the token endpoint hands one out to anyone without an account; it is good for 45 minutes, so it
# is cached and refreshed 15 minutes before it expires. ClickHouse reads the files in place with
# url(); nothing is downloaded to disk.
#
# A unit of work is one export file. The schema drifts between files (columns appear, a column is
# Int64 in one year and Float64 in another), so every file is DESCRIBEd first and the SELECT names
# only the columns that file has: a column it lacks becomes NULL or an empty array - never the 0 or
# '' that a missing Parquet column reads as - and a column that is required and absent fails the
# unit. A property the mapping below does not know is recorded in the ledger's unknown_columns and
# the monitor goes red, so a new field gets a column rather than being dropped in silence.

SS_ACCOUNT="https://pcstacitems.blob.core.windows.net/items"
SS_TOKEN_URL="https://planetarycomputer.microsoft.com/api/sas/v1/token/pcstacitems/items"
SS_COLLECTIONS="${SS_COLLECTIONS:-sentinel-1-rtc sentinel-1-grd landsat-c2-l2 sentinel-2-l2a}"
# Files in flight. Each one is an INSERT ... SELECT FROM url() on the writer holding a few hundred
# MB of Parquet; the writer's memory is shared with every other load (writer-memory-limit-shared).
SS_JOBS="${SS_JOBS:-3}"

ss_table() {
    case "$1" in
        sentinel-2-l2a) echo satellite_scenes_sentinel2_l2a ;;
        landsat-c2-l2)  echo satellite_scenes_landsat_c2_l2 ;;
        sentinel-1-grd) echo satellite_scenes_sentinel1_grd ;;
        sentinel-1-rtc) echo satellite_scenes_sentinel1_rtc ;;
        *) die "unknown collection: $1" ;;
    esac
}

# ss_token - a SAS token for pcstacitems/items, cached until 15 minutes before it expires.
# Fetching one per call is not an option: the endpoint answers 429 to a few requests in a row.
ss_token() {
    local f="$STATE_DIR/sas.json" tok
    if [ -s "$f" ] && tok="$(python3 -I -c '
import json, sys, datetime
d = json.load(open(sys.argv[1]))
exp = datetime.datetime.fromisoformat(d["msft:expiry"].replace("Z", "+00:00"))
if exp - datetime.datetime.now(datetime.timezone.utc) < datetime.timedelta(minutes=15):
    sys.exit(1)
print(d["token"])' "$f" 2>/dev/null)"; then
        printf '%s' "$tok"
        return 0
    fi
    curl -fsS --retry 5 --retry-delay 10 --max-time 60 "$SS_TOKEN_URL" > "$f.$$" \
        || die "cannot get a SAS token from $SS_TOKEN_URL"
    mv "$f.$$" "$f"
    python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["token"], end="")' "$f"
}

# ss_url <file> - the file's URL with the token. Blob names hold ':' and '+', which must be escaped.
ss_url() { printf '%s/%s?%s' "$SS_ACCOUNT" "$(sed -e 's/:/%3A/g' -e 's/+/%2B/g' <<<"$1")" "$(ss_token)"; }

# ss_exports <collection> - "period_start file last_modified size", newest file per period only.
ss_exports() { python3 -I "$DATASET_DIR/list_exports.py" "$(ss_token)" "$1"; }

# The STAC envelope: the same in every row of a collection, or derivable from the id.
SS_IGNORED="collection type stac_version stac_extensions links"

# ss_mapping <collection> - "target<TAB>source<TAB>expression", where {} is the source column.
# Every target column of the table but source_file and exported_at must appear here exactly once.
ss_mapping() {
    local common
    common="id	id	{}
datetime	datetime	{}
platform	platform	{}
footprint	geometry	CAST(if(variantType({}) = 'Polygon', [{}.Polygon], {}.MultiPolygon) AS MultiPolygon)
footprint_type	geometry	variantType({})
west	bbox	{}.xmin
south	bbox	{}.ymin
east	bbox	{}.xmax
north	bbox	{}.ymax
assets	assets	mapFromArrays(arrayFilter((k, h) -> h != '', JSONExtractKeys(toJSONString({})), arrayMap(k -> JSONExtractString(toJSONString({}), k, 'href'), JSONExtractKeys(toJSONString({})))), arrayFilter(h -> h != '', arrayMap(k -> JSONExtractString(toJSONString({}), k, 'href'), JSONExtractKeys(toJSONString({})))))"
    case "$1" in
        sentinel-2-l2a) cat <<EOF
$common
constellation	constellation	{}
instruments	instruments	{}
mgrs_tile	s2:mgrs_tile	{}
relative_orbit	sat:relative_orbit	{}
orbit_state	sat:orbit_state	{}
proj_epsg	proj:epsg	{}
cloud_cover	eo:cloud_cover	{}
high_proba_clouds_percentage	s2:high_proba_clouds_percentage	{}
medium_proba_clouds_percentage	s2:medium_proba_clouds_percentage	{}
thin_cirrus_percentage	s2:thin_cirrus_percentage	{}
cloud_shadow_percentage	s2:cloud_shadow_percentage	{}
vegetation_percentage	s2:vegetation_percentage	{}
not_vegetated_percentage	s2:not_vegetated_percentage	{}
water_percentage	s2:water_percentage	{}
snow_ice_percentage	s2:snow_ice_percentage	{}
unclassified_percentage	s2:unclassified_percentage	{}
dark_features_percentage	s2:dark_features_percentage	{}
nodata_pixel_percentage	s2:nodata_pixel_percentage	{}
degraded_msi_data_percentage	s2:degraded_msi_data_percentage	{}
saturated_defective_pixel_percentage	s2:saturated_defective_pixel_percentage	{}
mean_solar_zenith	s2:mean_solar_zenith	{}
mean_solar_azimuth	s2:mean_solar_azimuth	{}
reflectance_conversion_factor	s2:reflectance_conversion_factor	{}
product_type	s2:product_type	{}
processing_baseline	s2:processing_baseline	{}
datatake_type	s2:datatake_type	{}
datatake_id	s2:datatake_id	{}
granule_id	s2:granule_id	{}
datastrip_id	s2:datastrip_id	{}
product_uri	s2:product_uri	{}
generation_time	s2:generation_time	parseDateTime64BestEffort({}, 3, 'UTC')
EOF
        ;;
        landsat-c2-l2) cat <<EOF
$common
instruments	instruments	{}
scene_id	landsat:scene_id	{}
wrs_path	landsat:wrs_path	toUInt16({})
wrs_row	landsat:wrs_row	toUInt16({})
wrs_type	landsat:wrs_type	{}
collection_category	landsat:collection_category	{}
collection_number	landsat:collection_number	{}
correction	landsat:correction	{}
cloud_cover	eo:cloud_cover	{}
cloud_cover_land	landsat:cloud_cover_land	{}
sun_azimuth	view:sun_azimuth	{}
sun_elevation	view:sun_elevation	{}
off_nadir	view:off_nadir	{}
gsd	gsd	{}
proj_epsg	proj:epsg	{}
proj_shape	proj:shape	{}
proj_transform	proj:transform	{}
doi	sci:doi	{}
description	description	{}
created	created	{}
EOF
        ;;
        # platform is upper-cased: the source writes SENTINEL-1A until May 2025 and sentinel-1a
        # from January 2025 (both, for five months), and a GROUP BY would split one satellite in two.
        sentinel-1-grd|sentinel-1-rtc) cat <<EOF
${common/$'platform\tplatform\t{}'/$'platform\tplatform\tupper({})'}
start_datetime	start_datetime	{}
end_datetime	end_datetime	{}
constellation	constellation	{}
platform_international_designator	sat:platform_international_designator	{}
instrument_mode	sar:instrument_mode	{}
product_type	sar:product_type	{}
resolution	s1:resolution	{}
polarizations	sar:polarizations	{}
orbit_state	sat:orbit_state	{}
relative_orbit	sat:relative_orbit	{}
absolute_orbit	sat:absolute_orbit	{}
datatake_id	s1:datatake_id	toUInt32({})
slice_number	s1:slice_number	toUInt16({})
total_slices	s1:total_slices	toUInt16({})
orbit_source	s1:orbit_source	{}
product_timeliness	s1:product_timeliness	{}
processing_level	s1:processing_level	{}
instrument_configuration_id	s1:instrument_configuration_ID	toUInt16({})
processing_datetime	s1:processing_datetime	parseDateTime64BestEffort({}, 6, 'UTC')
product_identifier	s1:product_identifier	{}
frequency_band	sar:frequency_band	{}
center_frequency	sar:center_frequency	{}
observation_direction	sar:observation_direction	{}
looks_range	sar:looks_range	{}
looks_azimuth	sar:looks_azimuth	{}
looks_equivalent_number	sar:looks_equivalent_number	{}
resolution_range	sar:resolution_range	{}
resolution_azimuth	sar:resolution_azimuth	{}
pixel_spacing_range	sar:pixel_spacing_range	{}
pixel_spacing_azimuth	sar:pixel_spacing_azimuth	{}
shape	s1:shape	{}
proj_epsg	proj:epsg	{}
proj_bbox	proj:bbox	{}
proj_shape	proj:shape	{}
proj_transform	proj:transform	{}
proj_centroid_lat	proj:centroid	{}.lat
proj_centroid_lon	proj:centroid	{}.lon
EOF
        ;;
        *) die "unknown collection: $1" ;;
    esac
}

# ss_load_unit <collection> <period_start> <file> <last_modified>
ss_load_unit() {
    local coll="$1" period="$2" file="$3" lm="$4"
    local t; t="$(ss_table "$coll")"
    local tag; tag="$(md5sum <<<"$file" | cut -c1-16)"
    local qid="satellite_scenes-$coll-$tag"
    local w="$WORK_DIR/unit.$tag"
    local url; url="$(ss_url "$file")"
    local short="$coll ${period:0:10}"
    mkdir -p "$w"

    ch_query "DESCRIBE url('$url', Parquet) FORMAT TSV" --use_hive_partitioning 0 > "$w/describe" 2>"$w/err" \
        || { warn "$short: cannot read the file's schema: $(tail -c 300 "$w/err")"; return 1; }
    cut -f1 "$w/describe" > "$w/have"
    local file_rows
    file_rows="$(ch_query "SELECT count() FROM url('$url', Parquet)" --use_hive_partitioning 0 2>"$w/err")" \
        || { warn "$short: cannot count the file's rows: $(tail -c 300 "$w/err")"; return 1; }
    ch_query "SELECT name, type FROM system.columns WHERE database = '$DB' AND table = '$t'
              ORDER BY position FORMAT TSVRaw" > "$w/types" \
        || { warn "$short: cannot read the columns of $t"; return 1; }

    ss_mapping "$coll" > "$w/mapping"
    python3 -I "$DATASET_DIR/build_select.py" "$DB" "$t" "$url" "$file" "$lm" \
        "$w/types" "$w/have" "$SS_IGNORED" < "$w/mapping" > "$w/sql" 2>"$w/err" \
        || { warn "$short: $(cat "$w/err")"; return 1; }
    local q uc
    q="$(sed -n 1p "$w/sql")"; uc="$(sed -n 2p "$w/sql")"
    [ "$uc" = "[]" ] || warn "$short: properties this loader does not map: $uc"

    # A deterministic query id, and the parts of a previous attempt with it dropped first: a run
    # that died after the INSERT and before the ledger row leaves a fully loaded file that the
    # next run will load again. The table is a ReplacingMergeTree on the id, so a double load
    # would collapse anyway, but only when a merge gets round to it - this keeps count() honest.
    drop_parts_of "$t" "$qid"
    log "$short: loading $(printf "%'d" "$file_rows") scenes"
    # insert_null_as_default = 0: a NULL bound for a non-Nullable column is an error, not a zero.
    if ! ch_query "$q" --query_id "$qid" --insert_null_as_default 0 --use_hive_partitioning 0 --max_threads 8 --max_insert_threads 4 \
            --max_memory_usage 20000000000 >/dev/null 2>"$w/err"; then
        warn "$short: insert failed: $(tail -c 500 "$w/err" | tr '\n' ' ')"
        drop_parts_of "$t" "$qid"
        return 1
    fi
    local n; n="$(inserted_rows "$qid")"
    if [ "$n" != "$file_rows" ]; then
        warn "$short: wrote $n rows for a file of $file_rows; dropping them"
        drop_parts_of "$t" "$qid"
        return 1
    fi
    ch_query "INSERT INTO \`$DB\`.satellite_scenes_files
              (collection, period_start, file, last_modified, file_rows, rows_loaded, unknown_columns)
              VALUES ('$coll', '$period', '$file', '$lm', $file_rows, $n, $uc)" >/dev/null \
        || { warn "$short: loaded, but the ledger row could not be written"; return 1; }
    rm -rf "$w"
    ss_supersede "$coll" "$period" || { warn "$short: loaded, but the older exports could not be removed"; return 1; }
    log "$short: $(printf "%'d" "$n") scenes"
}

# ss_supersede <collection> <period_start>
# Removes the rows of every older export of a period that has a newer one in the ledger, then
# their ledger rows. Run after each load and again at the start of every run, so a run that died
# between the two steps is finished by the next one. Each newer file is a superset of the older,
# so this loses nothing - and it is what removes a scene Planetary Computer has withdrawn, which
# a ReplacingMergeTree alone would keep for ever. "Newer" is decided as list_exports.py decides
# it: the later last datetime in the file name, then the later Last-Modified.
ss_supersede() {
    local coll="$1" period="$2" t old list
    t="$(ss_table "$coll")"
    old="$(ch_query "
        SELECT file FROM \`$DB\`.satellite_scenes_files FINAL
        WHERE collection = '$coll' AND period_start = '$period'
        ORDER BY extract(file, '_([^_]+)\\.parquet\$') DESC, last_modified DESC
        LIMIT 1000 OFFSET 1")" || return 1
    [ -n "$old" ] || return 0
    list="$(sed "s/.*/'&'/" <<<"$old" | paste -sd,)"
    log "$coll ${period:0:10}: removing $(wc -l <<<"$old") superseded export(s)"
    ch_query "DELETE FROM \`$DB\`.\`$t\` WHERE source_file IN ($list)" >/dev/null || return 1
    ch_query "DELETE FROM \`$DB\`.satellite_scenes_files WHERE collection = '$coll' AND file IN ($list)" >/dev/null
}

# ss_supersede_all - finish any supersede an interrupted run left half done.
ss_supersede_all() {
    local coll period
    while IFS=$'\t' read -r coll period; do
        [ -n "$coll" ] || continue
        ss_supersede "$coll" "$period"
    done < <(ch_query "SELECT collection, period_start FROM \`$DB\`.satellite_scenes_files FINAL
                       GROUP BY collection, period_start HAVING count() > 1 FORMAT TSV")
}

# ss_pending - "collection period file last_modified" for every newest export not in the ledger.
ss_pending() {
    local done_f="$WORK_DIR/done.txt" coll
    ch_query "SELECT file FROM \`$DB\`.satellite_scenes_files FINAL" > "$done_f" \
        || die "cannot read the ledger"
    for coll in $SS_COLLECTIONS; do
        ss_exports "$coll" > "$WORK_DIR/exports.$coll" || die "cannot list the $coll export"
        # FILENAME, not NR == FNR: with an empty ledger - the first run - NR == FNR is true all
        # through the second file too, and every export would read as already loaded.
        awk -F'\t' -v c="$coll" -v ledger="$done_f" \
            'FILENAME == ledger { done[$0] = 1; next } !($2 in done) { print c "\t" $1 "\t" $2 "\t" $3 }' \
            "$done_f" "$WORK_DIR/exports.$coll"
    done
}
