# USGS National Minerals Information Center historical statistics: Data Series 140 (US, ~90
# commodities, from 1900) and Data Series 896 (world production by country, six commodities).
#
# Both are lists of .xlsx workbooks linked from usgs.gov pages and served from the USGS web
# bucket. DS140 links most of them through a "media file" page per commodity, which holds the
# workbook's real URL; a few are linked directly. There is no index file, so the pages are the
# index - and a page that cannot be read, or lists far fewer workbooks than it did, stops the run
# rather than producing a smaller dataset.
#
# About 100 workbooks and 5 MB, so every load is a full reload into staging, swapped at the end.
UM_UA="${UM_UA:-ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)}"
UM_DS140_PAGE="https://www.usgs.gov/centers/national-minerals-information-center/historical-statistics-mineral-and-material-commodities"
UM_DS896_PAGE="https://www.usgs.gov/centers/nmic/historical-global-statistics-mineral-and-material-commodities"
UM_DS140_MIN="${UM_DS140_MIN:-85}"   # 92 on 2026-11-29
UM_DS896_MIN="${UM_DS896_MIN:-6}"

um_get() { curl -fsSL --retry 4 --retry-delay 10 --max-time 300 -A "$UM_UA" "$@"; }

# um_workbooks -> "series<TAB>url" for every workbook.
um_workbooks() {
    local page links l x n140 n896 out=""
    page="$(um_get "$UM_DS140_PAGE")" || die "could not read the DS140 page"
    links="$(grep -oE 'href="[^"]*"' <<<"$page" | sed 's/^href="//; s/"$//' \
             | grep -E 'historical-statistics-data-series-140|ds140[^"]*\.xlsx?$' | sort -u)"
    while IFS= read -r l; do
        [ -n "$l" ] || continue
        case "$l" in
            *.xls|*.xlsx) x="$l" ;;
            /media/files/*)
                x="$(um_get "https://www.usgs.gov$l" | grep -oE 'https://[^"]*\.xlsx?' | sort -u | head -1 || true)"
                [ -n "$x" ] || die "DS140: $l links no workbook"
                sleep 0.5 ;;
            *) continue ;;
        esac
        out+="ds140"$'\t'"$x"$'\n'
    done <<<"$links"
    page="$(um_get "$UM_DS896_PAGE")" || die "could not read the DS896 page"
    # Linked through Office's online viewer: the workbook URL is the src= parameter.
    while IFS= read -r x; do
        out+="ds896"$'\t'"https://d9-wret.s3.us-west-2.amazonaws.com/assets/palladium/production/mineral-pubs/historical-statistics/global/$x"$'\n'
    done < <(grep -oE 'ds896-[a-z0-9-]+\.xlsx' <<<"$page" | sort -u)
    out="$(printf '%s' "$out" | sort -u)"
    n140="$(grep -c '^ds140' <<<"$out" || true)"; n896="$(grep -c '^ds896' <<<"$out" || true)"
    [ "$n140" -ge "$UM_DS140_MIN" ] || die "the DS140 page lists $n140 workbooks, expected at least $UM_DS140_MIN"
    [ "$n896" -ge "$UM_DS896_MIN" ] || die "the DS896 page lists $n896 workbooks, expected at least $UM_DS896_MIN"
    printf '%s\n' "$out"
}

# um_load <series staging> <files staging> <series> <url>
um_load() {
    local ss="$1" sf="$2" series="$3" url="$4" name f hdr bytes etag
    name="$(basename "$url")"; name="${name%.xlsx}"; name="${name%.xls}"
    f="$WORK_DIR/wb/$name.xlsx"; hdr="$f.headers"
    mkdir -p "$WORK_DIR/wb"
    um_get -D "$hdr" -o "$f" "$url" || die "$series: could not download $url"
    case "$url" in *.xls) die "$series: $url is a legacy .xls, which xlsx.py cannot read" ;; esac
    bytes="$(stat -c %s "$f")"
    etag="$(tr -d '\r' <"$hdr" | awk 'tolower($1) == "etag:" { $1 = ""; e = substr($0, 2) } END { print e }')"
    python3 -I "$DATASET_DIR/xlsx.py" "$f" "$series" "$name" 2>"$f.summary" \
        | ch --query "INSERT INTO \`$DB\`.\`$ss\` FORMAT JSONEachRow" \
        || die "$name: the insert failed: $(tail -c 400 "$f.summary")"
    python3 -I -c "
import json, sys
s = json.load(open(sys.argv[1]))
if not s['sheets']:
    sys.exit(sys.argv[1] + ': no sheet with a Year or Country header')
for sh in s['sheets']:
    print(json.dumps({'series': sys.argv[2], 'file': sys.argv[3], 'url': sys.argv[4],
                      'sheet': sh['sheet'], 'commodity': sh['commodity'], 'title': sh['title'],
                      'units_note': sh['units_note'], 'last_modification': sh['last_modification'],
                      'footnotes': sh['footnotes'], 'rows': sh['rows'], 'bytes': int(sys.argv[5]),
                      'etag': sys.argv[6], 'loaded_at': sys.argv[7]}))
" "$f.summary" "$series" "$name" "$url" "$bytes" "$etag" "$(date -u '+%F %T')" \
        | ch --query "INSERT INTO \`$DB\`.\`$sf\` FORMAT JSONEachRow" \
        || die "$name: the parser did not finish or the ledger insert failed: $(tail -c 300 "$f.summary")"
    rm -f "$f" "$hdr" "$f.summary"
}

um_run() {
    local list ss sf series url bad
    list="$(um_workbooks)"
    if [ -n "${UM_ONLY:-}" ]; then
        list="$(grep -E "$UM_ONLY" <<<"$list" || true)"
        warn "UM_ONLY=$UM_ONLY: $(grep -c . <<<"$list") workbook(s) only - a smoke test, not a load"
    fi
    log "$(grep -c . <<<"$list") workbooks"
    ss="$(create_staging usgs_minerals_series)"
    sf="$(create_staging usgs_minerals_files)"
    while IFS=$'\t' read -r series url; do
        [ -n "$url" ] || continue
        um_load "$ss" "$sf" "$series" "$url"
    done <<<"$list"
    bad="$(ch_query "
        SELECT arrayStringConcat(groupArray(file || ' ' || toString(l) || '/' || toString(t)), ', ')
        FROM (SELECT file, sum(rows) AS l FROM \`$DB\`.\`$sf\` GROUP BY file) AS a
        LEFT JOIN (SELECT file, count() AS t FROM \`$DB\`.\`$ss\` GROUP BY file) AS b USING (file)
        WHERE l != t")"
    [ -z "$bad" ] || die "staged values disagree with what the parser read (file parsed/staged): $bad"
    replace_from_staging usgs_minerals_series "$ss"
    replace_from_staging usgs_minerals_files "$sf"
}
