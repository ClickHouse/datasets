# PLATEAU buildings, from Pacific Spatial Solutions' FLATEAU v2 conversion on Source Cooperative.
#
# https://source.coop/pacificspatial/flateau-2-0  -  CC BY 4.0, derived from MLIT Project PLATEAU.
#
# PLATEAU is the Japanese government's 3D city model programme. It publishes CityGML, one dataset per
# municipality and survey year; FLATEAU converts every dataset into the same fixed set of Parquet
# tables, one file per table per municipality, with NULL wherever the source has no value. 303
# datasets, 29.3 million buildings, about 12 GiB.
#
# THE UNIT IS THE WHOLE COLLECTION. It is small enough that a run downloads every file, loads each
# target table into a staging table in batches of municipalities (see plateau_batches), checks
# every batch against the manifest's counts and swaps all six tables at the end - about fifteen
# minutes. So there is no ledger and nothing to resume: a run that dies leaves the published
# tables as they were, and the next run starts again (the download is kept until a run succeeds). The update re-does this when the
# manifest changes, which is how a new municipality or a re-conversion arrives.
#
# The manifest is items.parquet, the STAC index of the collection: one row per dataset, with the
# size and row count of every table file. Every count the loader checks comes from it.
#
# The geometry is read as WKB bytes and decoded per row, as eubucco does. 298 of the 303 footprint
# files type GEOM as Polygon, but five - Yokohama, Nagoya, Osaka, Kitakyushu and Kakegawa - hold a
# few MultiPolygons (426 in all, 2026-11-28) and so type it as the catch-all Geometry, which no
# single declared shape can read. Every footprint becomes a MultiPolygon.

PLATEAU_BASE="${PLATEAU_BASE:-https://data.source.coop/pacificspatial/flateau-2-0/flateau-v2-by-city}"

# The eleven tables FLATEAU defines. A municipality has a file for a table only if the source had
# rows for it; the first four exist for all of them.
PLATEAU_SOURCE_TABLES="building_lod0 building_centroid_lod0 building_detail building_data_quality
    building_large_customer_facility building_risk_flooding building_risk_tsunami
    building_risk_high_tide building_risk_inland_flooding building_risk_land_slide
    building_risk_reservoir_flooding"

# The six hazard tables load into one, plateau_building_risks, with the hazard as a column: the
# name after the prefix is what goes into `hazard`.
PLATEAU_HAZARDS="flooding tsunami high_tide inland_flooding land_slide reservoir_flooding"

# plateau_manifest <dir> - downloads items.parquet and writes <dir>/files.tsv:
#   <item id> <table> <href> <bytes> <rows>
# one line per file that exists. An asset is NULL for a table the municipality does not have.
plateau_manifest() {
    local dir="$1" t union=""
    curl -fsS --retry 5 --retry-all-errors --max-time 300 -o "$dir/items.parquet.tmp" "$PLATEAU_BASE/items.parquet" \
        || die "could not download the manifest"
    mv "$dir/items.parquet.tmp" "$dir/items.parquet"
    for t in $PLATEAU_SOURCE_TABLES; do
        [ -z "$union" ] || union+=" UNION ALL "
        union+="SELECT id, '$t', assets.$t.href, assets.$t.\`file:size\`, assets.$t.\`table:row_count\`
                FROM file('$dir/items.parquet') WHERE assets.$t.href IS NOT NULL"
    done
    ch_local --query "SELECT * FROM ($union) ORDER BY 1, 2" --output-format TSV > "$dir/files.tsv"
}

# plateau_download <dir> - every file in files.tsv into <dir>/files/, each checked against the size
# the manifest states. A file already there at the right size is kept, so an interrupted download
# picks up where it was. Source Cooperative serves these from Cloudflare; eight at a time is gentle.
plateau_download() {
    local dir="$1" bad
    mkdir -p "$dir/files"
    # The URL's basename is the file name: <item>_<table>.parquet, unique across the collection.
    awk -F'\t' '{print $3, $4}' "$dir/files.tsv" \
        | xargs -P "${PLATEAU_JOBS:-8}" -n 2 bash -c '
            # xargs appends its two words after the fixed argument: $1 is the directory.
            dir="$1"; href="$2"; size="$3"; f="$dir/files/$(basename "$href")"
            [ -f "$f" ] && [ "$(stat -c %s "$f")" = "$size" ] && exit 0
            curl -fsS --retry 5 --retry-all-errors --max-time 1800 -o "$f.tmp" "$href" && mv "$f.tmp" "$f"
        ' _ "$dir" || true
    # Checked afterwards rather than trusting the exit codes: what matters is that every file is here
    # and is the size the manifest says.
    bad="$(awk -F'\t' '{print $3 "\t" $4}' "$dir/files.tsv" | while IFS=$'\t' read -r href size; do
        f="$dir/files/$(basename "$href")"
        [ -f "$f" ] && [ "$(stat -c %s "$f")" = "$size" ] || echo "$href"
    done)"
    [ -z "$bad" ] || die "$(wc -l <<<"$bad") file(s) missing or the wrong size, e.g. $(head -1 <<<"$bad")"
}

# plateau_check_schema <dir> <source table> <target table>
#
# Two guards, both against failures that load the wrong data without an error.
#
# Every file of one source table must have the same columns. The insert reads them all through
# one glob with the schema of the first, and a Parquet file missing a column is filled with the
# type's default rather than refused - the CSVWithNames trap in another format. FLATEAU promises a
# fixed schema; this holds them to it.
#
# And every source column must exist in the target. The insert goes over as Native, which matches
# columns by name and drops an unknown one in silence (commons lost its EXIF that way), so a column
# FLATEAU adds in a later conversion would vanish from the table without a word.
plateau_check_schema() {
    local dir="$1" src="$2" target="$3" schemas missing
    schemas="$(ch_local --query "
        SELECT DISTINCT arrayStringConcat(arrayMap(c -> c.name, columns), ',')
        FROM file('$dir/files/*_$src.parquet', ParquetMetadata)" --output-format TSVRaw)" \
        || die "$src: could not read the Parquet metadata"
    [ "$(grep -c . <<<"$schemas")" = 1 ] \
        || die "$src: the files do not share one schema: $(tr '\n' '|' <<<"$schemas" | cut -c1-500)"
    missing="$(comm -23 <(tr ',' '\n' <<<"$schemas" | grep -vx GEOM | sort) \
                        <(ch_query "SELECT name FROM system.columns WHERE database = '$DB' AND table = '$target'" | sort))"
    [ -z "$missing" ] || die "$src: columns not in $target, which the insert would drop: $(tr '\n' ' ' <<<"$missing")"
}

# plateau_expected <dir> <source table> <items> - the rows the manifest says the files of that table
# hold, for the comma-separated items given.
plateau_expected() {
    awk -F'\t' -v t="$2" -v items=",$3," '$2 == t && index(items, "," $1 ",") {n += $5} END {print n + 0}' "$1/files.tsv"
}

# plateau_batches <dir> <source table> - the items that have a file for that table, in groups of up
# to PLATEAU_BATCH_ROWS rows by the manifest's counts, one comma-separated group per line.
#
# THE UNIT OF AN INSERT IS A BATCH, NOT THE COLLECTION. One insert of all 29 million footprints
# ran the server into its memory limit: measured on a test server, an insert's peak grew with the
# rows it carried - 1.16 GiB for 1.25 million buildings - and the whole collection would have
# wanted ~27 GiB of a writer whose memory every loader shares. Two million rows a batch keeps an
# insert near 2 GiB and makes a few dozen inserts per table. A municipality is never split.
plateau_batches() {
    awk -F'\t' -v t="$2" -v max="${PLATEAU_BATCH_ROWS:-2000000}" '
        $2 == t {
            if (n > 0 && n + $5 > max) { print b; b = ""; n = 0 }
            b = (b == "" ? $1 : b "," $1); n += $5
        }
        END { if (b != "") print b }' "$1/files.tsv"
}

# plateau_glob <dir> <items> <source table> - the file() path for those items' files. Braces only
# when there are several: a one-alternative {a} is not a glob, and looks for a file named "{a}".
plateau_glob() {
    case "$2" in
        *,*) echo "$1/files/{$2}_$3.parquet" ;;
        *)   echo "$1/files/$2_$3.parquet" ;;
    esac
}

# plateau_insert <dir> <staging> <expected rows> <label> <SELECT for clickhouse local>
# One insert, its row count checked against the manifest. The staging table is thrown away on any
# failure, so a short insert is never swapped in.
plateau_insert() {
    local dir="$1" staging="$2" expected="$3" label="$4" query="$5" rows produced target unknown
    # Every output column must be a column of the table. Native matches by name and drops the
    # rest without a word - and a join renames a column that both sides have to s.<name>, which is
    # how gml_id came out of the footprint query as `s.gml_id` in the first draft of this loader.
    # Both lists are taken first and must be non-empty: a query that failed is not a clean bill.
    produced="$(ch_local --query "DESCRIBE ($query)" --output-format TSV | cut -f1 | sort)" \
        || die "$label: could not describe the query"
    target="$(ch_query "SELECT name FROM system.columns WHERE database = '$DB' AND table = '$staging'" | sort)" \
        || die "$label: could not read the columns of $staging"
    [ -n "$produced" ] && [ -n "$target" ] || die "$label: no columns to compare"
    unknown="$(comm -23 <(echo "$produced") <(echo "$target"))"
    [ -z "$unknown" ] || die "$label: the query produces columns $staging does not have: $(tr '\n' ' ' <<<"$unknown")"
    INSERT_QUERY_ID="plateau-$staging-$(date -u +%s%N)"
    CH_INSERT_ARGS=(--max_insert_threads 4 --max_memory_usage 60000000000)
    ch_insert_local "$staging" "$query" --max_memory_usage 60000000000 \
        || die "$label: the insert failed"
    rows="$(inserted_rows "$INSERT_QUERY_ID")"
    [ "$rows" = "$expected" ] || die "$label: the manifest says $expected rows and $rows arrived"
    [ "${PLATEAU_QUIET:-0}" = 1 ] || log "$label: $(printf "%'d" "$rows") rows"
}

# The manifest as a table: one row per PLATEAU dataset.
plateau_load_datasets() {
    local dir="$1" s="$2" n
    n="$(ch_local --query "SELECT count() FROM file('$dir/items.parquet')")"
    plateau_insert "$dir" "$s" "$n" plateau_datasets "
        SELECT id AS item_id,
               \`plateau:dataset_id\` AS dataset_id,
               \`plateau:jis_code\` AS city_code,
               toUInt16(\`plateau:fiscal_year\`) AS fiscal_year,
               \`plateau:spec_version\` AS spec_version,
               title,
               \`plateau:title_ja\` AS title_ja,
               \`plateau:area_ja\` AS area_ja,
               toDate(start_datetime) AS period_start,
               toDate(end_datetime) AS period_end,
               \`plateau:building_count\` AS buildings,
               \`plateau:table_row_counts\`.building_detail AS detail_rows,
               \`plateau:table_row_counts\`.building_large_customer_facility AS large_customer_facility_rows,
               ifNull(\`plateau:table_row_counts\`.building_risk_flooding, 0)
                 + ifNull(\`plateau:table_row_counts\`.building_risk_tsunami, 0)
                 + ifNull(\`plateau:table_row_counts\`.building_risk_high_tide, 0)
                 + ifNull(\`plateau:table_row_counts\`.building_risk_inland_flooding, 0)
                 + ifNull(\`plateau:table_row_counts\`.building_risk_land_slide, 0)
                 + ifNull(\`plateau:table_row_counts\`.building_risk_reservoir_flooding, 0) AS risk_rows,
               bbox.xmin AS west, bbox.ymin AS south, bbox.xmax AS east, bbox.ymax AS north,
               created, updated,
               concat('$PLATEAU_BASE/', id, '/') AS url
        FROM file('$dir/items.parquet')"
}

# plateau_item_columns - the columns every table gets from the manifest, by the item id in the file
# name. A join against the manifest, so that a row cannot arrive without its dataset.
plateau_item_join() {
    local dir="$1"
    echo "INNER JOIN (SELECT id AS item_id, \`plateau:dataset_id\` AS dataset_id,
                             toUInt16(\`plateau:fiscal_year\`) AS fiscal_year
                      FROM file('$dir/items.parquet')) AS m ON m.item_id = s.item_id"
}

# The footprints, with the centroid from the centroid file.
#
# building_centroid_lod0 repeats every attribute of building_lod0 and differs only in GEOM, a
# point. That point is the one thing in it worth having, so it becomes `lon`/`lat` here, joined on
# (dataset, gml_id) - gml_id is unique within a dataset - rather than a second copy of 29 million
# rows. The join is INNER and the count is checked, so a building without its centroid stops the
# load instead of landing at 0,0.
#
# creation_date uses 0001-01-01 as a placeholder in the source; Date32 starts at 1900, where a cast
# would quietly clamp it. Anything before 1900 becomes NULL instead.
#
# The file schema is given explicitly, with GEOM read as bytes. It is taken from one file whose GEOM
# is Polygon or Geometry, whichever comes first; with GEOM overridden the rest is the same for all
# of them, which plateau_check_schema has established.
plateau_lod0_structure() {
    ch_local --query "DESCRIBE file('$(ls "$1"/files/*_building_lod0.parquet | head -1)')" --output-format TSV \
        | awk -F'\t' '{printf "%s%s %s", (NR > 1 ? ", " : ""), $1, ($1 == "GEOM" ? "String" : $2)}'
}

plateau_load_buildings() {
    local dir="$1" s="$2" items="$3" lod0_structure="$4"
    plateau_insert "$dir" "$s" "$(plateau_expected "$dir" building_lod0 "$items")" "plateau_buildings ($items)" "
        WITH wkb(readWKTPolygon('POLYGON((0 0,1 0,1 1,0 0))')) AS safe_poly,
             wkb(readWKTMultiPolygon('MULTIPOLYGON(((0 0,1 0,1 1,0 0)))')) AS safe_mp
        SELECT m.dataset_id AS dataset_id, m.fiscal_year AS fiscal_year,
               -- gml_id by name: it is on both sides of the centroid join, and s.* would call
               -- it s.gml_id, which the insert would drop. plateau_insert checks for this.
               s.* EXCEPT (item_id, gml_id, GEOM, wkb_type, creation_date, termination_date),
               s.gml_id AS gml_id,
               if(s.creation_date < '1900-01-01', NULL, s.creation_date) AS creation_date,
               if(s.termination_date < '1900-01-01', NULL, s.termination_date) AS termination_date,
               -- 3 is a WKB polygon, 6 a multipolygon. if() evaluates both branches for every
               -- row, so each reader is handed a shape it can read; see eubucco/lib.sh.
               if(s.wkb_type = 6,
                  readWKBMultiPolygon(if(s.wkb_type = 6, s.GEOM, safe_mp)),
                  [readWKBPolygon(if(s.wkb_type = 3, s.GEOM, safe_poly))]) AS footprint,
               c.lon AS lon, c.lat AS lat
        FROM (
            SELECT *, replaceRegexpOne(_file, '_building_lod0[.]parquet\$', '') AS item_id,
                   reinterpretAsUInt32(substring(GEOM, 2, 4)) AS wkb_type
            FROM file('$(plateau_glob "$dir" "$items" building_lod0)', Parquet, '$lod0_structure')
            WHERE throwIf(wkb_type NOT IN (3, 6), 'a footprint that is neither a polygon nor a multipolygon') = 0
        ) AS s
        $(plateau_item_join "$dir")
        INNER JOIN (
            SELECT replaceRegexpOne(_file, '_building_centroid_lod0[.]parquet\$', '') AS item_id, gml_id,
                   readWKBPoint(GEOM) AS p, p.1 AS lon, p.2 AS lat
            FROM file('$(plateau_glob "$dir" "$items" building_centroid_lod0)', Parquet, 'gml_id Nullable(String), GEOM String')
            WHERE throwIf(reinterpretAsUInt32(substring(GEOM, 2, 4)) != 1, 'a centroid that is not a point') = 0
        ) AS c ON c.item_id = s.item_id AND c.gml_id = s.gml_id
        SETTINGS join_algorithm = 'parallel_hash'"
}

# A table loaded as-is: the file columns plus the dataset. <src> is the FLATEAU table name.
plateau_load_plain() {
    local dir="$1" s="$2" items="$3" src="$4" target="$5"
    plateau_insert "$dir" "$s" "$(plateau_expected "$dir" "$src" "$items")" "$target ($items)" "
        SELECT m.dataset_id AS dataset_id, m.fiscal_year AS fiscal_year, s.* EXCEPT (item_id)
        FROM (SELECT *, replaceRegexpOne(_file, '_${src}[.]parquet\$', '') AS item_id
              FROM file('$(plateau_glob "$dir" "$items" "$src")')) AS s
        $(plateau_item_join "$dir")"
}

# One hazard into plateau_building_risks. `description_code` is text in five hazard tables and a
# number in land_slide; it is converted here because the Native cast would turn a NULL number into
# the string '0' rather than ''.
plateau_load_hazard() {
    local dir="$1" s="$2" items="$3" hazard="$4" src="building_risk_$4"
    plateau_insert "$dir" "$s" "$(plateau_expected "$dir" "$src" "$items")" "plateau_building_risks ($hazard: $items)" "
        SELECT '$hazard' AS hazard, m.dataset_id AS dataset_id, m.fiscal_year AS fiscal_year,
               s.* EXCEPT (item_id) REPLACE (ifNull(toString(s.description_code), '') AS description_code)
        FROM (SELECT *, replaceRegexpOne(_file, '_${src}[.]parquet\$', '') AS item_id
              FROM file('$(plateau_glob "$dir" "$items" "$src")')) AS s
        $(plateau_item_join "$dir")"
}

# plateau_each <dir> <source table> <label> <command...> - runs the command once per batch of that
# table's files, with the batch's items appended, and logs the total once.
plateau_each() {
    local dir="$1" src="$2" label="$3" items n=0 total=0; shift 3
    while read -r items; do
        [ -n "$items" ] || continue
        PLATEAU_QUIET=1 "$@" "$items"
        total=$((total + $(plateau_expected "$dir" "$src" "$items")))
        n=$((n + 1))
    done < <(plateau_batches "$dir" "$src")
    [ "$n" -gt 0 ] || warn "$label: no files in the manifest"
    log "$label: $(printf "%'d" "$total") rows in $n insert(s)"
}

# Argument-order adapters for plateau_each, which appends the batch's items last.
plateau_load_buildings_batch() { plateau_load_buildings "$1" "$2" "$4" "$3"; }
plateau_load_plain_batch()     { plateau_load_plain "$1" "$2" "$5" "$3" "$4"; }
plateau_load_hazard_batch()    { plateau_load_hazard "$1" "$2" "$4" "$3"; }

# plateau_build <dir> - loads every table into staging, then swaps them all in. The swaps happen
# only once every staging table is complete and checked, so the six tables always come from the
# same manifest.
plateau_build() {
    local dir="$1" t h
    local -A staging=()
    for t in plateau_datasets plateau_buildings plateau_building_details plateau_building_data_quality \
             plateau_large_customer_facilities plateau_building_risks; do
        staging[$t]="$(create_staging "$t")"
    done

    plateau_check_schema "$dir" building_lod0 plateau_buildings
    plateau_check_schema "$dir" building_centroid_lod0 plateau_buildings
    plateau_check_schema "$dir" building_detail plateau_building_details
    plateau_check_schema "$dir" building_data_quality plateau_building_data_quality
    plateau_check_schema "$dir" building_large_customer_facility plateau_large_customer_facilities
    for h in $PLATEAU_HAZARDS; do
        ls "$dir"/files/*_building_risk_$h.parquet >/dev/null 2>&1 || continue
        plateau_check_schema "$dir" "building_risk_$h" plateau_building_risks
    done

    plateau_load_datasets "$dir" "${staging[plateau_datasets]}"
    plateau_each "$dir" building_lod0 plateau_buildings \
        plateau_load_buildings_batch "$dir" "${staging[plateau_buildings]}" "$(plateau_lod0_structure "$dir")"
    plateau_each "$dir" building_detail plateau_building_details \
        plateau_load_plain_batch "$dir" "${staging[plateau_building_details]}" building_detail plateau_building_details
    plateau_each "$dir" building_data_quality plateau_building_data_quality \
        plateau_load_plain_batch "$dir" "${staging[plateau_building_data_quality]}" building_data_quality plateau_building_data_quality
    plateau_each "$dir" building_large_customer_facility plateau_large_customer_facilities \
        plateau_load_plain_batch "$dir" "${staging[plateau_large_customer_facilities]}" building_large_customer_facility plateau_large_customer_facilities
    for h in $PLATEAU_HAZARDS; do
        plateau_each "$dir" "building_risk_$h" "plateau_building_risks ($h)" \
            plateau_load_hazard_batch "$dir" "${staging[plateau_building_risks]}" "$h"
    done

    for t in "${!staging[@]}"; do
        replace_from_staging "$t" "${staging[$t]}"
    done
}
