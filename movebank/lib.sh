# The Movebank Data Repository: published animal-tracking data packages, each with a DOI and a license.
# https://datarepository.movebank.org/  (DSpace 7; the REST API needs no account for these.)
MOVEBANK_INDEX_COLS="study_id String, title String, doi String, handle String, license String,
    license_uri String, authors String, subjects String, issued String, url String, file String"

# movebank_index -> the index TSV, built once per run of the populate and cached in the work directory.
movebank_index() {
    local out="$WORK_DIR/index.tsv"
    if [ ! -s "$out" ]; then
        log "listing the published data packages"
        python3 "$DATASET_DIR/populate/movebank_index.py" > "$out.tmp"
        [ -s "$out.tmp" ] || die "the repository returned no data packages"
        mv "$out.tmp" "$out"
        log "$(wc -l < "$out") tracking files across $(cut -f1 "$out" | sort -u | wc -l) packages"
    fi
    cat "$out"
}

# movebank_load_study <staging table> <study_id>: every tracking CSV of one package.
# Columns are selected by name from the file's own header: Movebank's core set is always present, but
# each study adds its own sensor columns on top and no two agree on them.
movebank_load_study() {
    local t="$1" id="$2" url file dest n=0
    while IFS=$'\t' read -r url file; do
        dest="$WORK_DIR/current.csv"
        curl -fsSL --max-time 1800 --retry 5 --retry-delay 5 "$url" -o "$dest" || { warn "$id: cannot fetch $file"; continue; }
        ch_insert_local "$t" "
            SELECT
                '$id' AS study_id,
                toString(\`study-name\`) AS study_name,
                toString(\`individual-taxon-canonical-name\`) AS taxon,
                toString(\`individual-local-identifier\`) AS individual,
                toString(\`tag-local-identifier\`) AS tag,
                toString(\`sensor-type\`) AS sensor,
                parseDateTime64BestEffortOrZero(toString(timestamp), 3) AS time,
                toFloat64OrZero(toString(\`location-long\`)) AS lon,
                toFloat64OrZero(toString(\`location-lat\`)) AS lat,
                toUInt64OrZero(toString(\`event-id\`)) AS event_id
            FROM file('$dest', CSVWithNames)
            WHERE time != 0 AND lat BETWEEN -85.0511 AND 85.0511 AND lon BETWEEN -180 AND 180" \
            || warn "$id: cannot read $file"
        n=$((n + 1))
        rm -f "$dest"
    done < <(movebank_index | awk -v id="$id" -F'\t' '$1 == id {print $10 "\t" $11}')
    [ "$n" != 0 ] || warn "$id: no files loaded"
}

# The package metadata, with the file list and the event counts of what was actually loaded.
movebank_load_studies() {
    local s
    ch_query "DROP TABLE IF EXISTS \`$DB\`.movebank_index_tmp"
    ch_query "CREATE TABLE \`$DB\`.movebank_index_tmp ($MOVEBANK_INDEX_COLS)
              ENGINE = MergeTree ORDER BY study_id SETTINGS disk = '$(dataset_disk)'"
    movebank_index | ch --query "INSERT INTO \`$DB\`.movebank_index_tmp FORMAT TSV"
    s="$(create_staging movebank_studies)"
    ch_query "INSERT INTO \`$DB\`.\`$s\`
        SELECT
            i.study_id, any(i.title), any(i.doi), any(i.handle), any(i.license), any(i.license_uri),
            splitByChar('|', any(i.authors)), splitByChar('|', any(i.subjects)),
            parseDateTimeBestEffortOrZero(any(i.issued))::Date,
            groupArray(i.file),
            any(e.events)
        FROM \`$DB\`.movebank_index_tmp AS i
        LEFT JOIN (SELECT study_id, count() AS events FROM \`$DB\`.movebank_events GROUP BY study_id) AS e
               ON i.study_id = e.study_id
        GROUP BY i.study_id"
    replace_from_staging movebank_studies "$s"
    ch_query "DROP TABLE \`$DB\`.movebank_index_tmp"
    log "movebank_studies: $(table_rows movebank_studies) packages"
}
