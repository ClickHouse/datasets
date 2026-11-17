# Natural Earth is published as Shapefiles on naturalearthdata.com and as GeoJSON in the project's
# own repository, maintained by the same cartographers. The GeoJSON is used here: it is the same
# data, it needs no shapefile reader on the machine, and its coordinate arrays go straight into
# ClickHouse geo columns.
#
# Pinned to a release rather than master, because the shapes are the dataset: a silent change to
# a coastline would be a silent change to every query that joins against it.
NE_UA="${NE_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
NE_REF="${NE_REF:-v5.1.2}"
NE_RAW="https://raw.githubusercontent.com/nvkelso/natural-earth-vector/$NE_REF/geojson"
NE_API="https://api.github.com/repos/nvkelso/natural-earth-vector/contents/geojson?ref=$NE_REF"

# ne_layer_list -> "<filename> <bytes>" per layer
ne_layer_list() {
    curl -fsSL --max-time 180 -A "$NE_UA" "$NE_API" | python3 -I -c "
import json, sys
for f in json.load(sys.stdin):
    if f['name'].endswith('.geojson'):
        print(f['name'], f['size'])
" || die "could not list the Natural Earth layers"
}

# ne_load_all <features staging> <layers staging>
ne_load_all() {
    local sf="$1" scat="$2"
    local file bytes scale layer n=0 summary
    while read -r file bytes; do
        [ -n "$file" ] || continue
        # ne_10m_admin_0_countries.geojson -> scale 10m, layer admin_0_countries
        scale="$(sed -E 's/^ne_([0-9]+m)_.*/\1/' <<<"$file")"
        layer="$(sed -E 's/^ne_[0-9]+m_(.*)\.geojson$/\1/' <<<"$file")"
        if [ "$scale" = "$file" ]; then warn "$file: cannot read a scale out of the name, skipped"; continue; fi

        fetch "$NE_RAW/$file" "$file" || { warn "$file: could not download"; continue; }
        r2_upload "$file" "$(r2_raw_prefix "geojson/$file")"

        # Rows on stdout, the summary on stderr, so the pipe carries only rows. pipefail is on
        # from common.sh, so a parser that dies takes the insert with it.
        python3 -I "$DATASET_DIR/parse.py" "$file" "$scale" "$layer" 2>"$WORK_DIR/cur.summary" \
            | ch --query "INSERT INTO \`$DB\`.\`$sf\` FORMAT JSONEachRow" \
            || die "$file: the insert failed: $(head -c 300 "$WORK_DIR/cur.summary")"
        summary="$(cat "$WORK_DIR/cur.summary")"

        # One catalogue row per layer, from what the parser saw rather than a kept list. The
        # geometry it records is the plural form, which is how the rows are stored.
        python3 -I -c "
import json, sys
s = json.loads(sys.argv[1])
if not s.get('features'):
    sys.exit(0)
plural = {'Polygon': 'MultiPolygon', 'LineString': 'MultiLineString', 'Point': 'Point',
          'MultiPolygon': 'MultiPolygon', 'MultiLineString': 'MultiLineString', 'MultiPoint': 'Point'}
counts = {}
for t, n in s['types'].items():
    counts[plural.get(t, t)] = counts.get(plural.get(t, t), 0) + n
print(json.dumps({'scale': sys.argv[2], 'layer': sys.argv[3],
                  'geometry': max(counts, key=counts.get),
                  'features': s['features'], 'property_keys': s['keys'], 'bytes': int(sys.argv[4])}))
" "$summary" "$scale" "$layer" "$bytes" \
            | ch --query "INSERT INTO \`$DB\`.\`$scat\` FORMAT JSONEachRow" || die "$file: the catalogue insert failed"

        rm -f "$file" "$WORK_DIR/cur.summary"
        n=$((n + 1))
        [ $((n % 25)) -ne 0 ] || log "$n layers, $(table_rows "$sf") features"
    done < <(ne_layer_list)
    [ "$n" -gt 0 ] || die "no layers were loaded"
    log "$n layers read"
}
