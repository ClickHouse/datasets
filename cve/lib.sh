# The CVE catalogue, from the CVE Program's own record list, plus CISA KEV and FIRST's EPSS.
#
# https://github.com/CVEProject/cvelistV5  -  free to use per the CVE Program Terms of Use.
# See cve/LICENSE-cve.txt for all three sources and their terms.
#
# THE CVE PROGRAM PUBLISHES THE WHOLE CATALOGUE AS A GITHUB RELEASE, about every hour:
#
#   <date>_all_CVEs_at_midnight.zip.zip   641 MB, the complete set as of midnight UTC
#   <date>_delta_CVEs_at_<HHMM>Z.zip      ~4 MB, everything changed in the last hour
#
# The full bundle is DOUBLE-ZIPPED - the outer archive contains cves.zip, which contains the
# tree - which is not a typo in this loader but how the asset is actually built. Unpacked it is
# 413,350 files and 4.1 GiB; ClickHouse reads the whole tree through one glob in ten seconds, so
# nothing is converted or concatenated first.
#
# A CVE RECORD IS AMENDED IN PLACE, which is why every table here is a ReplacingMergeTree. The
# delta re-files whole records, not diffs, so loading one is an insert and the engine collapses
# the old version on merge. The main table replaces on date_updated so the newest filing wins;
# the child tables have no such column, so their sort keys have to identify a row uniquely
# rather than merely locate it.
#
# THE ENRICHMENT LIVES IN A SEPARATE CONTAINER. containers.cna is what the assigning authority
# filed; containers.adp[] is what others added afterwards - in practice almost entirely CISA's
# Vulnrichment programme, which supplies CVSS for records whose CNA gave none, plus SSVC
# decision points and CWE mappings. Both are read, and `container` says which is which.

CVE_REPO="${CVE_REPO:-CVEProject/cvelistV5}"
CVE_KEV_URL="${CVE_KEV_URL:-https://www.cisa.gov/sites/default/files/feeds/known_exploited_vulnerabilities.json}"
CVE_EPSS_BASE="${CVE_EPSS_BASE:-https://epss.empiricalsecurity.com}"
# EPSS has published a file a day since this date; earlier dates 404.
CVE_EPSS_FROM="${CVE_EPSS_FROM:-2021-04-14}"

# cve_release_asset <substring> - the download URL of the newest release asset matching it.
cve_release_asset() {
    curl -sS --fail --max-time 120 -H "Accept: application/vnd.github+json" \
        "https://api.github.com/repos/$CVE_REPO/releases?per_page=1" \
    | python3 -c "
import json, sys
rel = json.load(sys.stdin)
if not rel: sys.exit('no releases')
for a in rel[0]['assets']:
    if '$1' in a['name']:
        print(a['browser_download_url']); break
else:
    sys.exit('no asset matching $1 in ' + rel[0]['tag_name'])
"
}

# cve_unpack <zip> <dest> - unpack a bundle, following the double-zip if there is one.
cve_unpack() {
    local zip="$1" dest="$2"
    rm -rf "$dest"; mkdir -p "$dest"
    unzip -oq "$zip" -d "$dest" || { warn "could not unpack $zip"; return 1; }
    local inner
    inner="$(find "$dest" -maxdepth 1 -name '*.zip' | head -1)"
    if [ -n "$inner" ]; then
        unzip -oq "$inner" -d "$dest/inner" || { warn "could not unpack the inner $inner"; return 1; }
        rm -f "$inner"
    fi
    local n
    n="$(find "$dest" -name 'CVE-*.json' | wc -l)"
    [ "$n" -gt 0 ] || { warn "$zip unpacked to no CVE records"; return 1; }
    echo "$n"
}

# The expressions every select needs: the id, and the metrics from both containers ranked so the
# newest CVSS wins and the CNA's own score beats an enricher's at the same version.
CVE_COMMON="
    JSONExtractString(json, 'cveMetadata', 'cveId') AS cve_id,
    toUInt16OrZero(splitByChar('-', cve_id)[2]) AS cve_year,
    ['cvssV4_0', 'cvssV3_1', 'cvssV3_0', 'cvssV2_0'] AS kinds,
    arrayConcat(
        arrayMap(m -> (m, 'cna'), JSONExtractArrayRaw(json, 'containers', 'cna', 'metrics')),
        arrayFlatten(arrayMap(a -> arrayMap(m -> (m, JSONExtractString(a, 'providerMetadata', 'shortName')),
            JSONExtractArrayRaw(a, 'metrics')), JSONExtractArrayRaw(json, 'containers', 'adp')))
    ) AS metrics"

# cve_select <glob>
cve_select() {
    cat <<SQL
WITH
$CVE_COMMON,
    JSONExtractArrayRaw(json, 'containers', 'cna', 'descriptions') AS descs,
    arrayFilter(d -> JSONExtractString(d, 'lang') LIKE 'en%', descs) AS en_descs,
    if(empty(en_descs), descs, en_descs) AS pick_desc,
    -- Weaknesses as filed by the CNA and as added by any enricher, in that order.
    arrayConcat(
        arrayFlatten(arrayMap(p -> JSONExtractArrayRaw(p, 'descriptions'),
            JSONExtractArrayRaw(json, 'containers', 'cna', 'problemTypes'))),
        arrayFlatten(arrayMap(a -> arrayFlatten(arrayMap(p -> JSONExtractArrayRaw(p, 'descriptions'),
            JSONExtractArrayRaw(a, 'problemTypes'))), JSONExtractArrayRaw(json, 'containers', 'adp')))
    ) AS problems,
    arraySort(x -> x.1, arrayFilter(x -> x.1 < 990, arrayMap(m -> (
        toUInt16(indexOf(kinds, arrayFirst(k -> JSONHas(m.1, k), kinds))) * 10
            + if(indexOf(kinds, arrayFirst(k -> JSONHas(m.1, k), kinds)) = 0, 990, 0)
            + if(m.2 = 'cna', 0, 1),
        m.1, m.2), metrics))) AS ranked,
    if(empty(ranked), '', ranked[1].2) AS best,
    arrayFirst(k -> JSONHas(best, k), kinds) AS kind,
    arrayFirst(m -> JSONExtractString(m.1, 'other', 'type') = 'ssvc', metrics) AS ssvc,
    JSONExtractArrayRaw(ssvc.1, 'other', 'content', 'options') AS ssvc_opts
SELECT
    cve_id,
    cve_year,
    toUInt32OrZero(splitByChar('-', cve_id)[3]) AS cve_sequence,
    JSONExtractString(json, 'cveMetadata', 'state') AS state,
    JSONExtractString(json, 'cveMetadata', 'assignerShortName') AS assigner_short_name,
    JSONExtractString(json, 'cveMetadata', 'assignerOrgId') AS assigner_org_id,
    parseDateTime64BestEffortOrZero(JSONExtractString(json, 'cveMetadata', 'dateReserved'), 3) AS date_reserved,
    parseDateTime64BestEffortOrZero(JSONExtractString(json, 'cveMetadata', 'datePublished'), 3) AS date_published,
    parseDateTime64BestEffortOrZero(JSONExtractString(json, 'cveMetadata', 'dateUpdated'), 3) AS date_updated,
    parseDateTime64BestEffortOrZero(JSONExtractString(json, 'cveMetadata', 'dateRejected'), 3) AS date_rejected,
    parseDateTime64BestEffortOrZero(JSONExtractString(json, 'containers', 'cna', 'datePublic'), 3) AS date_public,
    JSONExtractString(json, 'containers', 'cna', 'title') AS title,
    JSONExtractString(pick_desc[1], 'value') AS description,
    JSONExtractString(pick_desc[1], 'lang') AS description_lang,
    arrayDistinct(arrayFilter(x -> x != '', arrayMap(p -> JSONExtractString(p, 'cweId'), problems))) AS cwe_ids,
    arrayDistinct(arrayFilter(x -> x != '', arrayMap(p -> JSONExtractString(p, 'description'), problems))) AS cwe_names,
    arrayDistinct(arrayFilter(x -> x != '', arrayMap(i -> JSONExtractString(i, 'capecId'),
        JSONExtractArrayRaw(json, 'containers', 'cna', 'impacts')))) AS capec_ids,
    JSONExtractString(best, kind, 'version') AS cvss_version,
    toFloat32(JSONExtractFloat(best, kind, 'baseScore')) AS cvss_score,
    JSONExtractString(best, kind, 'baseSeverity') AS cvss_severity,
    JSONExtractString(best, kind, 'vectorString') AS cvss_vector,
    if(empty(ranked), '', ranked[1].3) AS cvss_source,
    arrayFirst(x -> x != '', arrayMap(o -> JSONExtractString(o, 'Exploitation'), ssvc_opts)) AS ssvc_exploitation,
    arrayFirst(x -> x != '', arrayMap(o -> JSONExtractString(o, 'Automatable'), ssvc_opts)) AS ssvc_automatable,
    arrayFirst(x -> x != '', arrayMap(o -> JSONExtractString(o, 'Technical Impact'), ssvc_opts)) AS ssvc_technical_impact,
    toUInt32(length(JSONExtractArrayRaw(json, 'containers', 'cna', 'affected'))) AS affected_count,
    toUInt32(length(JSONExtractArrayRaw(json, 'containers', 'cna', 'references'))
           + arraySum(arrayMap(a -> length(JSONExtractArrayRaw(a, 'references')),
                               JSONExtractArrayRaw(json, 'containers', 'adp')))) AS reference_count,
    toUInt32(length(metrics)) AS metric_count,
    JSONExtract(json, 'containers', 'cna', 'tags', 'Array(String)') AS cna_tags,
    json AS record
FROM file('$1', JSONAsString)
WHERE cve_id != ''
SQL
}

# cve_affected_select <glob> - one row per version claim, and one for a product with no versions.
cve_affected_select() {
    cat <<SQL
WITH
    JSONExtractString(json, 'cveMetadata', 'cveId') AS cve_id,
    toUInt16OrZero(splitByChar('-', cve_id)[2]) AS cve_year,
    arrayJoin(JSONExtractArrayRaw(json, 'containers', 'cna', 'affected')) AS aff,
    JSONExtractArrayRaw(aff, 'versions') AS vs,
    -- '{}' keeps a product that lists no versions: the claim still matters.
    arrayJoin(if(empty(vs), ['{}'], vs)) AS v
SELECT
    cve_id, cve_year,
    JSONExtractString(aff, 'vendor') AS vendor,
    JSONExtractString(aff, 'product') AS product,
    JSONExtractString(aff, 'packageName') AS package_name,
    JSONExtractString(aff, 'packageURL') AS package_url,
    JSONExtractString(aff, 'collectionURL') AS collection_url,
    JSONExtractString(aff, 'repo') AS repo,
    JSONExtractString(aff, 'defaultStatus') AS default_status,
    JSONExtractString(v, 'status') AS version_status,
    JSONExtractString(v, 'version') AS version,
    JSONExtractString(v, 'versionType') AS version_type,
    JSONExtractString(v, 'lessThan') AS less_than,
    JSONExtractString(v, 'lessThanOrEqual') AS less_than_or_equal,
    JSONExtract(aff, 'platforms', 'Array(String)') AS platforms,
    JSONExtract(aff, 'cpes', 'Array(String)') AS cpes,
    JSONExtract(aff, 'modules', 'Array(String)') AS modules,
    JSONExtract(aff, 'programFiles', 'Array(String)') AS program_files
FROM file('$1', JSONAsString)
WHERE cve_id != ''
SQL
}

# cve_references_select <glob> - the CNA's links and any enricher's, tagged with which.
cve_references_select() {
    cat <<SQL
WITH
    JSONExtractString(json, 'cveMetadata', 'cveId') AS cve_id,
    toUInt16OrZero(splitByChar('-', cve_id)[2]) AS cve_year,
    arrayJoin(arrayConcat(
        arrayMap(r -> (r, 'cna'), JSONExtractArrayRaw(json, 'containers', 'cna', 'references')),
        arrayFlatten(arrayMap(a -> arrayMap(r -> (r, JSONExtractString(a, 'providerMetadata', 'shortName')),
            JSONExtractArrayRaw(a, 'references')), JSONExtractArrayRaw(json, 'containers', 'adp')))
    )) AS ref
SELECT
    cve_id, cve_year,
    JSONExtractString(ref.1, 'url') AS url,
    JSONExtractString(ref.1, 'name') AS name,
    JSONExtract(ref.1, 'tags', 'Array(String)') AS tags,
    ref.2 AS container
FROM file('$1', JSONAsString)
WHERE cve_id != '' AND url != ''
SQL
}

# cve_metrics_select <glob> - every score from every container, not just the chosen one.
#
# CVSS v4.0 RENAMED THE IMPACT METRICS. What v3.x calls confidentialityImpact is
# vulnConfidentialityImpact in v4.0, and there is no `scope` at all. The COALESCE pairs map both
# onto one set of columns so a query does not have to branch on the version to read them.
cve_metrics_select() {
    cat <<SQL
WITH
$CVE_COMMON,
    arrayJoin(metrics) AS m,
    arrayFirst(k -> JSONHas(m.1, k), kinds) AS kind
SELECT
    cve_id, cve_year,
    m.2 AS container,
    JSONExtractString(m.1, kind, 'version') AS cvss_version,
    toFloat32(JSONExtractFloat(m.1, kind, 'baseScore')) AS base_score,
    JSONExtractString(m.1, kind, 'baseSeverity') AS base_severity,
    JSONExtractString(m.1, kind, 'vectorString') AS vector_string,
    JSONExtractString(m.1, kind, 'attackVector') AS attack_vector,
    JSONExtractString(m.1, kind, 'attackComplexity') AS attack_complexity,
    JSONExtractString(m.1, kind, 'privilegesRequired') AS privileges_required,
    JSONExtractString(m.1, kind, 'userInteraction') AS user_interaction,
    JSONExtractString(m.1, kind, 'scope') AS scope,
    ifNull(coalesce(nullIf(JSONExtractString(m.1, kind, 'confidentialityImpact'), ''),
             JSONExtractString(m.1, kind, 'vulnConfidentialityImpact')), '') AS confidentiality_impact,
    ifNull(coalesce(nullIf(JSONExtractString(m.1, kind, 'integrityImpact'), ''),
             JSONExtractString(m.1, kind, 'vulnIntegrityImpact')), '') AS integrity_impact,
    ifNull(coalesce(nullIf(JSONExtractString(m.1, kind, 'availabilityImpact'), ''),
             JSONExtractString(m.1, kind, 'vulnAvailabilityImpact')), '') AS availability_impact,
    JSONExtractString(m.1, 'other', 'type') AS other_type,
    JSONExtractString(m.1, 'other', 'content', 'value') AS other_value
FROM file('$1', JSONAsString)
-- SSVC entries carry no score - they are CISA's decision points, already flattened into the
-- main table - so they would be several hundred thousand rows of empty columns here. Genuine
-- non-CVSS ratings, like Red Hat's own severity, are kept.
WHERE cve_id != '' AND (kind != '' OR (other_type != '' AND other_type != 'ssvc'))
SQL
}

# cve_load_records <glob> <table> <select fn> - load one of the four record-derived tables.
cve_load_records() {
    local glob="$1" table="$2" fn="$3" qid rows
    qid="cve-$table-$(date -u +%s%N)"
    if ! INSERT_QUERY_ID="$qid" ch_insert_local "$table" "$($fn "$glob")" \
            --max_memory_usage 40000000000 --max_threads 8; then
        warn "$table: the insert failed"
        drop_parts_of "$table" "$qid"
        return 1
    fi
    rows="$(inserted_rows "$qid")"
    log "$table: $(printf "%'d" "${rows:-0}") rows"
}

# cve_load_kev - the whole KEV catalogue, which is small enough to replace every time.
cve_load_kev() {
    local f="$WORK_DIR/kev.json" n s
    fetch "$CVE_KEV_URL" "$f"
    n="$(python3 -c "import json;print(json.load(open('$f')).get('count',0))")"
    [ "${n:-0}" -gt 100 ] || { warn "KEV returned only ${n:-0} entries; not replacing the table"; return 1; }
    s="$(create_staging cve_kev)"
    ch_insert_local "$s" "
        WITH arrayJoin(JSONExtractArrayRaw(json, 'vulnerabilities')) AS v
        SELECT
            JSONExtractString(v, 'cveID') AS cve_id,
            JSONExtractString(v, 'vendorProject') AS vendor_project,
            JSONExtractString(v, 'product') AS product,
            JSONExtractString(v, 'vulnerabilityName') AS vulnerability_name,
            toDate(parseDateTimeBestEffortOrZero(JSONExtractString(v, 'dateAdded'))) AS date_added,
            JSONExtractString(v, 'shortDescription') AS short_description,
            JSONExtractString(v, 'requiredAction') AS required_action,
            toDate(parseDateTimeBestEffortOrZero(JSONExtractString(v, 'dueDate'))) AS due_date,
            JSONExtractString(v, 'knownRansomwareCampaignUse') AS known_ransomware_campaign_use,
            JSONExtractString(v, 'notes') AS notes,
            JSONExtract(v, 'cwes', 'Array(String)') AS cwes
        FROM file('$f', JSONAsString)
        WHERE cve_id != ''" || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; return 1; }
    replace_from_staging cve_kev "$s"
    log "cve_kev: $(table_rows cve_kev) known-exploited CVEs"
}

# cve_epss_days [max age in days] - the EPSS score dates not yet loaded, oldest first.
#
# NINE DAYS WERE NEVER PUBLISHED and never will be - 2024-12-01 answers with a 111-byte stub, and
# there are eight others scattered through the history. Without a bound, the hourly job would
# retry all of them forever and exit non-zero every time because the last one failed. So the
# hourly path asks only for recent days and the full gap scan belongs to populate, which is run
# deliberately.
cve_epss_days() {
    local window="${1:-0}"
    ch_query "
        WITH toDate('$CVE_EPSS_FROM') AS first_day
        SELECT d FROM (
            SELECT first_day + number AS d FROM numbers(dateDiff('day', first_day, today()) + 1)
        ) WHERE d NOT IN (SELECT DISTINCT score_date FROM \`$DB\`.cve_epss)
            AND ($window = 0 OR d >= today() - $window)
        ORDER BY d FORMAT TSV"
}

# cve_load_epss <YYYY-MM-DD>
#
# THE FILE FORMAT CHANGED TWICE AND THE LOADER HAS TO LOOK, not assume. Three shapes exist
# across the history, and assuming the newest one failed 289 of the 1,654 days:
#
#   2021-04   cve,epss                       - EPSS v1: no percentile column, no model line
#   2022-02   cve,epss,percentile            - percentile arrives, still no model line
#   today     #model_version:...  then the header
#
# So the first line is read before anything else: if it starts with '#' it is the model marker
# and is skipped, otherwise it is the header. The header then says whether percentile exists.
#
# percentile IS 0 FOR THE v1 DAYS because the column did not exist then, and 0 is also a legal
# percentile - the way to tell them apart is that a v1 day has max(percentile) = 0 across every
# row, and model_version is empty.
cve_load_epss() {
    local d="$1" f="$WORK_DIR/epss-$1.csv.gz" first model skip hdr struct pct qid rows
    if ! fetch "$CVE_EPSS_BASE/epss_scores-$d.csv.gz" "$f" 2>/dev/null || [ ! -s "$f" ]; then
        warn "epss $d: not published"; rm -f "$f"; return 1
    fi
    first="$(zcat "$f" 2>/dev/null | head -1)"
    case "$first" in
        \#*) model="$(sed -nE 's/.*model_version:([^,]*).*/\1/p' <<<"$first")"
             skip=1; hdr="$(zcat "$f" 2>/dev/null | sed -n 2p)" ;;
        *)   model=""; skip=0; hdr="$first" ;;
    esac
    case "$hdr" in
        cve,epss,percentile) struct="cve String, epss Float64, percentile Float64"; pct="toFloat32(percentile)" ;;
        cve,epss)            struct="cve String, epss Float64";                     pct="toFloat32(0)" ;;
        *) warn "epss $d: unrecognised header '"'"'$hdr'"'"'"; rm -f "$f"; return 1 ;;
    esac

    qid="cve-epss-$d"
    if ! INSERT_QUERY_ID="$qid" ch_insert_local cve_epss "
            SELECT cve AS cve_id, toDate('$d') AS score_date,
                   toFloat32(epss) AS epss, $pct AS percentile,
                   '$model' AS model_version
            FROM file('$f', CSVWithNames, '$struct')
            WHERE cve != ''" --input_format_csv_skip_first_lines "$skip"; then
        warn "epss $d: the insert failed"; drop_parts_of cve_epss "$qid"; rm -f "$f"; return 1
    fi
    rows="$(inserted_rows "$qid")"
    rm -f "$f"
    [ "${rows:-0}" -gt 1000 ] || { warn "epss $d: only ${rows:-0} rows; undoing"; drop_parts_of cve_epss "$qid"; return 1; }
    echo "${rows:-0}"
}
