# USGS mineral-deposit databases from mrdata.usgs.gov: the MRDS digest into usgs_mrds, and every
# table of MRDS's relational dump and of twenty other deposit databases into usgs_mrdata_records.
#
# All of it is a few hundred megabytes of zip files on one server, so every load is a full reload
# into staging tables swapped in at the end: a reader never sees half a reload, and a failed
# download anywhere stops the run before anything is swapped (a partial deposit database is worse
# than yesterday's complete one). Most of these databases have not changed in a decade; the update
# only reloads when a download's headers have changed.
MR_UA="${MR_UA:-ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)}"
MR_BASE="https://mrdata.usgs.gov"

# The digest's header, checked before it is read positionally (see the CSVWithNames trap).
MR_CSV_HEADER="dep_id,url,mrds_id,mas_id,site_name,latitude,longitude,region,country,state,county,com_type,commod1,commod2,commod3,oper_type,dep_type,prod_size,dev_stat,ore,gangue,other_matl,orebody_fm,work_type,model,alteration,conc_proc,names,ore_ctrl,reporter,hrock_unit,hrock_type,arock_unit,arock_type,structure,tectonic,ref,yfp_ba,yr_fst_prd,ylp_ba,yr_lst_prd,dy_ba,disc_yr,prod_yrs,discr,score"

# source <TAB> path under MR_BASE. usmin_topo is expanded from its download page, one zip a state.
mr_static_sources() {
    cat <<'EOF'
mrds_csv	/mrds/mrds-csv.zip
mrds	/mrds/rdbms-tab-all.zip
ardf	/ardf/ardf.zip
major_deposits	/major-deposits/ofr20051294-csv.zip
mineplant	/mineplant/mineplant-csv.zip
mineral_operations	/mineral-operations/minfac-csv.zip
copper_smelters	/copper/copper.zip
vms	/vms/vms-csv.zip
sedznpb	/sedznpb/sedznpb-csv.zip
sedexmvt	/sedexmvt/sedexmvt-csv.zip
porcu	/porcu/porcu-csv.zip
sedcu	/sedcu/sedcu-csv.zip
nicrpge	/nicrpge/nicrpge-csv.zip
carbonatite	/carbonatite/carbonatite-csv.zip
ree	/ree/ree-csv.zip
laterite	/laterite/laterite-csv.zip
asbestos	/asbestos/asbestos-csv.zip
phosphate	/phosphate/phosphate-csv.zip
podchrome	/podchrome/podchrome-csv.zip
sedau	/sedau/sedau-csv.zip
potash	/potash/potash-csv.zip
EOF
}

# mr_sources -> "source<TAB>url" for everything a load reads. MR_SOURCES=a,b narrows (smoke tests).
mr_sources() {
    local states
    {
        mr_static_sources | awk -F'\t' -v b="$MR_BASE" '{print $1 "\t" b $2}'
        # An empty or short listing is a refusing server, not a country with no states: die.
        states="$(curl -fsSL --retry 3 -A "$MR_UA" "$MR_BASE/usmin/" | grep -oE 'state/usmin-[A-Z]{2}\.zip' | sort -u)" \
            || die "could not list the USMIN topo state downloads"
        [ "$(wc -l <<<"$states")" -ge 50 ] || die "the USMIN topo page lists $(wc -l <<<"$states") state downloads, expected 50 or more"
        sed "s|^|usmin_topo\t$MR_BASE/usmin/|" <<<"$states" | awk -v n="${MR_USMIN_LIMIT:-1000}" 'NR <= n'
    } | if [ -n "${MR_SOURCES:-}" ]; then
        awk -F'\t' -v want=",${MR_SOURCES}," 'index(want, "," $1 ",")'
    else
        cat
    fi
}

# mr_head <url> -> "bytes<TAB>last_modified<TAB>etag"
mr_head() {
    curl -fsSIL --retry 3 --max-time 120 -A "$MR_UA" "$1" | tr -d '\r' | awk '
        tolower($1) == "content-length:" { len = $2 }
        tolower($1) == "last-modified:"  { $1 = ""; lm = substr($0, 2) }
        tolower($1) == "etag:"           { $1 = ""; et = substr($0, 2) }
        END { printf "%s\t%s\t%s\n", len + 0, lm, et }'
}

# mr_table_files <dir>: the table files a download holds. A compilation zip carries both its CSVs
# and a shapefile of the main table; the shapefile's .dbf repeats main.csv (truncated to dBASE's
# 255 characters), so .dbf files are read only from a download that has no CSV.
mr_table_files() {
    local d="$1"
    if find "$d" -iname '*.csv' | grep -q .; then
        find "$d" -iname '*.csv' | sort
    else
        find "$d" \( -iname '*.txt' -o -iname '*.dbf' \) | sort
    fi
}

# mr_load_digest <staging> <dir>: mrds.csv into usgs_mrds, positionally.
mr_load_digest() {
    local s="$1" d="$2" csv="$2/mrds.csv"
    [ -s "$csv" ] || die "mrds-csv.zip has no mrds.csv"
    [ "$(head -1 "$csv" | tr -d '\r')" = "$MR_CSV_HEADER" ] \
        || die "mrds.csv: the header changed; the positional read below would misassign columns. Got: $(head -1 "$csv" | cut -c1-300)"
    local cols="" c
    for c in ${MR_CSV_HEADER//,/ }; do cols="$cols, c_$c String"; done
    ch_insert_local "$s" "
        SELECT toUInt32(c_dep_id) AS dep_id, c_url AS url, c_mrds_id AS mrds_id, c_mas_id AS mas_id,
               c_site_name AS site_name,
               toFloat64OrNull(c_latitude) AS latitude, toFloat64OrNull(c_longitude) AS longitude,
               c_region AS region, c_country AS country, c_state AS state, c_county AS county,
               c_com_type AS com_type,
               arrayFilter(x -> x != '', arrayMap(x -> trimBoth(x), splitByChar(',', c_commod1))) AS commod1,
               arrayFilter(x -> x != '', arrayMap(x -> trimBoth(x), splitByChar(',', c_commod2))) AS commod2,
               arrayFilter(x -> x != '', arrayMap(x -> trimBoth(x), splitByChar(',', c_commod3))) AS commod3,
               c_oper_type AS oper_type, c_dep_type AS dep_type, c_prod_size AS prod_size,
               c_dev_stat AS dev_stat, c_ore AS ore, c_gangue AS gangue, c_other_matl AS other_matl,
               c_orebody_fm AS orebody_fm, c_work_type AS work_type, c_model AS model,
               c_alteration AS alteration, c_conc_proc AS conc_proc, c_names AS names,
               c_ore_ctrl AS ore_ctrl, c_reporter AS reporter, c_hrock_unit AS hrock_unit,
               c_hrock_type AS hrock_type, c_arock_unit AS arock_unit, c_arock_type AS arock_type,
               c_structure AS structure, c_tectonic AS tectonic, c_ref AS ref,
               c_yfp_ba AS yfp_ba, toInt16OrNull(c_yr_fst_prd) AS yr_fst_prd,
               c_ylp_ba AS ylp_ba, toInt16OrNull(c_yr_lst_prd) AS yr_lst_prd,
               c_dy_ba AS dy_ba, toInt16OrNull(c_disc_yr) AS disc_yr,
               c_prod_yrs AS prod_yrs, c_discr AS discr, c_score AS score
        FROM file('$csv', 'CSV', '${cols#, }')
        SETTINGS input_format_csv_skip_first_lines = 1" || die "the usgs_mrds insert failed"
    # The parser's side of the ledger: data lines of the file, counted by a CSV reader rather
    # than by the insert.
    python3 -I -c "
import csv, sys
csv.field_size_limit(1 << 30)
with open(sys.argv[1], newline='', encoding='utf-8', errors='replace') as f:
    print(sum(1 for _ in csv.reader(f)) - 1)" "$csv"
}

# mr_load_source <records staging> <digest staging> <ledger staging> <source> <url>
mr_load_source() {
    local sr="$1" sd="$2" sl="$3" src="$4" url="$5"
    local d="$WORK_DIR/src/$src/$(basename "$url" .zip)" zip head rows files sum
    zip="$d.zip"
    mkdir -p "$d"
    head="$(mr_head "$url")" || die "$src: HEAD $url failed"
    curl -fsSL --retry 5 --retry-delay 10 -A "$MR_UA" -o "$zip.part" "$url" || die "$src: could not download $url"
    mv -f "$zip.part" "$zip"
    rm -rf "$d" && mkdir -p "$d"
    unzip -qo "$zip" -d "$d" || die "$src: $url is not a readable zip"

    if [ "$src" = mrds_csv ]; then
        rows="$(mr_load_digest "$sd" "$d")"
        files=1
    else
        mapfile -t tf < <(mr_table_files "$d")
        [ "${#tf[@]}" -gt 0 ] || die "$src: $url holds no table files"
        python3 -I "$DATASET_DIR/records.py" "$src" "${tf[@]}" 2>"$d.summary" \
            | ch --query "INSERT INTO \`$DB\`.\`$sr\` FORMAT JSONEachRow" \
            || die "$src: the insert failed: $(tail -c 400 "$d.summary")"
        # One JSON line per file; a line that is not one is the parser's traceback.
        sum="$(python3 -I -c "
import json, sys
rows = files = 0
for line in open(sys.argv[1]):
    s = json.loads(line)
    rows += s['rows']; files += 1
print(rows, files)" "$d.summary")" || die "$src: the parser did not finish: $(tail -c 400 "$d.summary")"
        rows="${sum% *}"; files="${sum#* }"
    fi
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$src" "$url" "$head" "$files" "$rows" "$(date -u '+%F %T')" \
        | ch --query "INSERT INTO \`$DB\`.\`$sl\` (source, url, bytes, last_modified, etag, files, rows, loaded_at) FORMAT TSV" \
        || die "$src: the ledger insert failed"
    log "$src: $(basename "$url"): $files file(s), $rows rows"
    rm -rf "$d" "$zip"
}

mr_run() {
    local sr sd sl list n
    list="$(mr_sources)"
    n="$(grep -c . <<<"$list" || true)"
    [ "$n" -gt 0 ] || die "no sources to load (MR_SOURCES='${MR_SOURCES:-}')"
    [ -z "${MR_SOURCES:-}" ] || warn "MR_SOURCES=$MR_SOURCES: loading $n download(s) only - a smoke test, not a load"
    log "$n downloads"
    sr="$(create_staging usgs_mrdata_records)"
    sd="$(create_staging usgs_mrds)"
    sl="$(create_staging usgs_mrdata_sources)"
    while IFS=$'\t' read -r src url; do
        mr_load_source "$sr" "$sd" "$sl" "$src" "$url"
    done <<<"$list"

    # Before the swap: the ledger and the staged rows agree source by source. The ledger counts
    # what the parser read; the tables count what the server kept.
    local bad
    bad="$(ch_query "
        SELECT arrayStringConcat(groupArray(source || ' ' || toString(l) || '/' || toString(t)), ', ')
        FROM (SELECT source, sum(rows) AS l FROM \`$DB\`.\`$sl\` GROUP BY source) AS a
        LEFT JOIN (SELECT source, count() AS t FROM \`$DB\`.\`$sr\` GROUP BY source
                   UNION ALL SELECT 'mrds_csv', count() FROM \`$DB\`.\`$sd\`) AS b USING (source)
        WHERE l != t")"
    [ -z "$bad" ] || die "staged rows disagree with what was parsed (source parsed/staged): $bad"
    replace_from_staging usgs_mrdata_records "$sr"
    replace_from_staging usgs_mrds "$sd"
    replace_from_staging usgs_mrdata_sources "$sl"
}

# mr_changed: exit 0 when any download's headers differ from the last load's ledger (or a
# download is new or gone), 1 when everything is as loaded.
mr_changed() {
    local list now was
    list="$(mr_sources)"
    now="$(while IFS=$'\t' read -r src url; do
        printf '%s\t%s\t%s\n' "$src" "$url" "$(mr_head "$url" || die "HEAD $url failed")"
    done <<<"$list" | sort)"
    was="$(ch_query "SELECT source, url, bytes, last_modified, etag FROM \`$DB\`.usgs_mrdata_sources ORDER BY source, url FORMAT TSVRaw" | sort)"
    if [ "$now" = "$was" ]; then return 1; fi
    diff <(echo "$was") <(echo "$now") | head -20 | while IFS= read -r l; do log "changed: $l"; done
    return 0
}
