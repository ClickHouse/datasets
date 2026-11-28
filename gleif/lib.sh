# GLEIF - the Global LEI Index: every Legal Entity Identifier, who owns whom, and why not.
#
# https://www.gleif.org/en/lei-data/gleif-golden-copy-and-delta-files - CC0 1.0, per GLEIF's
# terms of use: "The data available through the Access Service are provided under the CC0
# licence". The BIC-to-LEI and MIC-to-LEI mapping files are SWIFT's, under SWIFT's own licence,
# which allows any use provided the copyright notice travels with the data; see
# gleif/LICENSE-gleif.txt.
#
# The golden copy is a full file, republished three times a day (00:00, 08:00, 16:00 UTC), in
# three concatenated record types, each a single CSV inside a zip:
#
#   lei2    the Level 1 records: one per LEI, name, addresses, status       3.5 M rows, 490 MB zip
#   rr      Level 2 relationship records: direct and ultimate parents         0.5 M rows,  25 MB zip
#   repex   reporting exceptions: why an entity reports no parent             6.5 M rows,  63 MB zip
#
# The publishes API states each file's record count, which is what every build is checked
# against. All three are small enough to rebuild whole from the zip every day (clickhouse-local
# reads straight out of the archive with `file('x.zip :: *.csv')`, so nothing is unpacked), and a
# replace cannot double anything. Each table is swapped in through its own staging table.
#
# Plus the mapping files GLEIF publishes beside it, one table for all of them:
#
#   isin-lei  ANNA's ISIN -> issuer LEI, daily, 9.5 M pairs
#   bic-lei   SWIFT's BIC -> LEI, monthly
#   mic-lei   SWIFT's market identifier code -> LEI of the operator, monthly
#   oc-lei    OpenCorporates company id -> LEI, every two weeks
#
# Traps, each handled here:
#   - The CSV has 338 columns and flattens every repeated element into numbered slots, at most
#     five of each (Entity.OtherEntityNames.OtherEntityName.1 ... .5). The columns are read by
#     position, but the position of every column used is looked up by its exact name in that
#     file's own header (gleif_resolve), so a reordered or renamed column fails the build instead
#     of filling a field with something else or with nothing.
#   - Five is a cap of the CSV, not of the data: 1,138 entities fill all five other-name slots
#     and 21,695 all five event slots on 2026-11-28; the JSON and XML editions carry the rest.
#   - Entity creation dates go back to real companies founded before 1900 and to 0001-01-01
#     placeholders (8,919 rows before 1900 on 2026-11-28). Current ClickHouse's Date32 holds them;
#     older versions start Date32 at 1900, so the verbatim date is kept as text beside it.
#   - Timestamps mix `2012-11-29T16:33:00.000Z`, `...T00:00:00Z` and `...+02:00`; all are parsed
#     to UTC.

GLEIF_API="${GLEIF_API:-https://goldencopy.gleif.org/api/v2/golden-copies/publishes/latest}"
GLEIF_MAPPING_API="${GLEIF_MAPPING_API:-https://mapping.gleif.org/api/v2}"
GLEIF_UA="${GLEIF_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
# The four mapping files, by the API's name for them, and the scheme each becomes in the table.
GLEIF_MAPPINGS="${GLEIF_MAPPINGS:-isin-lei:ISIN bic-lei:BIC mic-lei:MIC oc-lei:OpenCorporates}"

gleif_curl() { curl -fsS --retry 5 --retry-delay 10 --max-time 600 -A "$GLEIF_UA" "$@"; }

# gleif_publish -> "<kind>\t<publish date>\t<record count>\t<bytes>\t<url>" for lei2, rr, repex
gleif_publish() {
    gleif_curl "$GLEIF_API" | python3 -I -c '
import json, sys
d = json.load(sys.stdin)["data"]
out = []
for kind in ("lei2", "rr", "repex"):
    f = d[kind]["full_file"]["csv"]
    if f.get("delta_type") != "GoldenCopy":
        sys.exit("%s: not a golden copy: %r" % (kind, f.get("delta_type")))
    out.append((kind, d[kind]["publish_date"], int(f["record_count"]), int(f["size"]), f["url"]))
for o in out:
    print("\t".join(map(str, o)))
'
}

# gleif_mapping_latest <api name> -> "<id>\t<file name>\t<uploaded at>\t<download url>"
gleif_mapping_latest() {
    gleif_curl "$GLEIF_MAPPING_API/$1/latest" | python3 -I -c '
import json, sys
a = json.load(sys.stdin)["data"]
at = a["attributes"]
if not at.get("valid") or not at.get("processed"):
    sys.exit("the latest file is not marked valid and processed")
print("\t".join([a["id"], at["fileName"], at["uploadedAt"].replace("T", " ").rstrip("Z"), at["downloadLink"]]))
'
}

# gleif_download <url> <dest> [<expected bytes>] - whole file or nothing, size checked if known
gleif_download() {
    local url="$1" dest="$2" size="${3:-}"
    if [ -s "$dest" ] && { [ -z "$size" ] || [ "$(stat -c %s "$dest")" = "$size" ]; }; then
        return 0
    fi
    rm -f "$dest.part"
    gleif_curl --max-time 3600 -o "$dest.part" "$url" || { rm -f "$dest.part"; return 1; }
    if [ -n "$size" ] && [ "$(stat -c %s "$dest.part")" != "$size" ]; then
        warn "$(basename "$dest"): $(stat -c %s "$dest.part") bytes, the API says $size"
        rm -f "$dest.part"
        return 1
    fi
    mv "$dest.part" "$dest"
}

# gleif_header <zip> - the first line of the one CSV inside, as is
gleif_header() {
    ch_local --query "SELECT line FROM file('$1 :: *.csv', LineAsString) LIMIT 1" --output-format TSVRaw
}

# gleif_resolve <zip> < template - replaces every {{Column.Name}} with the cN that column has in
# this file's header, and {{STRUCTURE}} with 'c1 String, ..., cN String'. Dies on any name the
# header does not have.
gleif_resolve() {
    local header
    header="$(gleif_header "$1")" || return 1
    python3 -I -c '
import csv, re, sys
header = next(csv.reader([sys.argv[1].rstrip("\r\n")]))
pos = {}
for i, name in enumerate(header, 1):
    if name in pos:
        sys.exit("column %r appears twice in the header" % name)
    pos[name] = i
template = sys.stdin.read()
missing = sorted({m for m in re.findall(r"\{\{([^}]+)\}\}", template) if m != "STRUCTURE" and m not in pos})
if missing:
    sys.exit("not in the header: " + ", ".join(missing))
structure = ", ".join("c%d String" % i for i in range(1, len(header) + 1))
sys.stdout.write(re.sub(r"\{\{([^}]+)\}\}",
                        lambda m: "'"'"'" + structure + "'"'"'" if m.group(1) == "STRUCTURE" else "c%d" % pos[m.group(1)],
                        template))
' "$header"
}

# Expressions shared by the templates. {{X}} is a column of the file.
gleif_ts()  { printf "parseDateTime64BestEffortOrNull(nullIf({{%s}}, ''), 3, 'UTC')" "$1"; }

# gleif_address_tuple <prefix> - one other/transliterated address as a tuple, in the column
# order of the table's other_addresses element.
gleif_address_tuple() {
    local p="$1"
    printf "tuple({{%s.type}}, {{%s.xmllang}}, {{%s.FirstAddressLine}}, {{%s.AddressNumber}}, {{%s.AddressNumberWithinBuilding}}, {{%s.MailRouting}}, arrayFilter(x -> x != '', [{{%s.AdditionalAddressLine.1}}, {{%s.AdditionalAddressLine.2}}, {{%s.AdditionalAddressLine.3}}]), {{%s.City}}, {{%s.Region}}, {{%s.Country}}, {{%s.PostalCode}})" \
        "$p" "$p" "$p" "$p" "$p" "$p" "$p" "$p" "$p" "$p" "$p" "$p" "$p"
}

# gleif_lei_template - the SELECT for gleif_lei, before name resolution
gleif_lei_template() {
    local i names=() addrs=() succ=() events=() vas=() e
    for i in 1 2 3 4 5; do
        names+=("tuple({{Entity.OtherEntityNames.OtherEntityName.$i}}, {{Entity.OtherEntityNames.OtherEntityName.$i.xmllang}}, {{Entity.OtherEntityNames.OtherEntityName.$i.type}})")
    done
    for i in 1 2 3 4 5; do
        names+=("tuple({{Entity.TransliteratedOtherEntityNames.TransliteratedOtherEntityName.$i}}, {{Entity.TransliteratedOtherEntityNames.TransliteratedOtherEntityName.$i.xmllang}}, {{Entity.TransliteratedOtherEntityNames.TransliteratedOtherEntityName.$i.type}})")
    done
    for i in 1 2 3 4 5; do addrs+=("$(gleif_address_tuple "Entity.OtherAddresses.OtherAddress.$i")"); done
    for i in 1 2 3 4 5; do addrs+=("$(gleif_address_tuple "Entity.TransliteratedOtherAddresses.TransliteratedOtherAddress.$i")"); done
    for i in 1 2 3 4 5; do
        succ+=("tuple({{Entity.SuccessorEntity.$i.SuccessorLEI}}, {{Entity.SuccessorEntity.$i.SuccessorEntityName}})")
    done
    for i in 1 2 3 4 5; do
        e="Entity.LegalEntityEvents.LegalEntityEvent.$i"
        events+=("tuple({{$e.LegalEntityEventType}}, {{$e.event_status}}, {{$e.group_type}}, {{$e.group_id}}, {{$e.group_sequence_no}}, $(gleif_ts "$e.LegalEntityEventEffectiveDate"), $(gleif_ts "$e.LegalEntityEventRecordedDate"), {{$e.ValidationDocuments}}, {{$e.ValidationReference}})")
    done
    for i in 1 2 3 4 5; do
        e="Registration.OtherValidationAuthorities.OtherValidationAuthority.$i"
        vas+=("tuple({{$e.ValidationAuthorityID}}, {{$e.OtherValidationAuthorityID}}, {{$e.ValidationAuthorityEntityID}})")
    done
    local IFS=,
    cat <<SQL
SELECT
    {{LEI}} AS lei,
    {{Entity.LegalName}} AS legal_name,
    {{Entity.LegalName.xmllang}} AS legal_name_lang,
    arrayFilter(x -> x.1 != '', [${names[*]}]) AS other_names,
    {{Entity.LegalAddress.FirstAddressLine}} AS legal_address_line,
    {{Entity.LegalAddress.AddressNumber}} AS legal_address_number,
    {{Entity.LegalAddress.AddressNumberWithinBuilding}} AS legal_address_number_within_building,
    {{Entity.LegalAddress.MailRouting}} AS legal_address_mail_routing,
    arrayFilter(x -> x != '', [{{Entity.LegalAddress.AdditionalAddressLine.1}}, {{Entity.LegalAddress.AdditionalAddressLine.2}}, {{Entity.LegalAddress.AdditionalAddressLine.3}}]) AS legal_address_additional_lines,
    {{Entity.LegalAddress.City}} AS legal_city,
    {{Entity.LegalAddress.Region}} AS legal_region,
    {{Entity.LegalAddress.Country}} AS legal_country,
    {{Entity.LegalAddress.PostalCode}} AS legal_postal_code,
    {{Entity.LegalAddress.xmllang}} AS legal_address_lang,
    {{Entity.HeadquartersAddress.FirstAddressLine}} AS hq_address_line,
    {{Entity.HeadquartersAddress.AddressNumber}} AS hq_address_number,
    {{Entity.HeadquartersAddress.AddressNumberWithinBuilding}} AS hq_address_number_within_building,
    {{Entity.HeadquartersAddress.MailRouting}} AS hq_address_mail_routing,
    arrayFilter(x -> x != '', [{{Entity.HeadquartersAddress.AdditionalAddressLine.1}}, {{Entity.HeadquartersAddress.AdditionalAddressLine.2}}, {{Entity.HeadquartersAddress.AdditionalAddressLine.3}}]) AS hq_address_additional_lines,
    {{Entity.HeadquartersAddress.City}} AS hq_city,
    {{Entity.HeadquartersAddress.Region}} AS hq_region,
    {{Entity.HeadquartersAddress.Country}} AS hq_country,
    {{Entity.HeadquartersAddress.PostalCode}} AS hq_postal_code,
    {{Entity.HeadquartersAddress.xmllang}} AS hq_address_lang,
    arrayFilter(x -> x.1 != '' OR x.3 != '', [${addrs[*]}]) AS other_addresses,
    {{Entity.RegistrationAuthority.RegistrationAuthorityID}} AS registration_authority_id,
    {{Entity.RegistrationAuthority.OtherRegistrationAuthorityID}} AS other_registration_authority_id,
    {{Entity.RegistrationAuthority.RegistrationAuthorityEntityID}} AS registration_authority_entity_id,
    {{Entity.LegalJurisdiction}} AS legal_jurisdiction,
    {{Entity.EntityCategory}} AS entity_category,
    {{Entity.EntitySubCategory}} AS entity_sub_category,
    {{Entity.LegalForm.EntityLegalFormCode}} AS legal_form_code,
    {{Entity.LegalForm.OtherLegalForm}} AS other_legal_form,
    {{Entity.AssociatedEntity.type}} AS associated_entity_type,
    {{Entity.AssociatedEntity.AssociatedLEI}} AS associated_lei,
    {{Entity.AssociatedEntity.AssociatedEntityName}} AS associated_entity_name,
    {{Entity.EntityStatus}} AS entity_status,
    toDate32OrNull(substring({{Entity.EntityCreationDate}}, 1, 10)) AS entity_creation_date,
    substring({{Entity.EntityCreationDate}}, 1, 10) AS entity_creation_date_text,
    $(gleif_ts Entity.EntityExpirationDate) AS entity_expiration_date,
    {{Entity.EntityExpirationReason}} AS entity_expiration_reason,
    arrayFilter(x -> x.1 != '' OR x.2 != '', [${succ[*]}]) AS successors,
    arrayFilter(x -> x.1 != '', [${events[*]}]) AS events,
    $(gleif_ts Registration.InitialRegistrationDate) AS initial_registration_date,
    $(gleif_ts Registration.LastUpdateDate) AS last_update_date,
    {{Registration.RegistrationStatus}} AS registration_status,
    $(gleif_ts Registration.NextRenewalDate) AS next_renewal_date,
    {{Registration.ManagingLOU}} AS managing_lou,
    {{Registration.ValidationSources}} AS validation_sources,
    {{Registration.ValidationAuthority.ValidationAuthorityID}} AS validation_authority_id,
    {{Registration.ValidationAuthority.OtherValidationAuthorityID}} AS other_validation_authority_id,
    {{Registration.ValidationAuthority.ValidationAuthorityEntityID}} AS validation_authority_entity_id,
    arrayFilter(x -> x.1 != '' OR x.2 != '', [${vas[*]}]) AS other_validation_authorities,
    {{ConformityFlag}} AS conformity_flag,
    toDateTime('__PUBLISH__', 'UTC') AS publish_date
FROM file('__ZIP__ :: *.csv', CSV, {{STRUCTURE}})
SETTINGS input_format_csv_skip_first_lines = 1
SQL
}

gleif_relationships_template() {
    local i periods=() quals=() quants=()
    for i in 1 2 3 4 5; do
        periods+=("tuple({{Relationship.Period.$i.periodType}}, $(gleif_ts "Relationship.Period.$i.startDate"), $(gleif_ts "Relationship.Period.$i.endDate"))")
        quals+=("tuple({{Relationship.Qualifiers.$i.QualifierDimension}}, {{Relationship.Qualifiers.$i.QualifierCategory}})")
        quants+=("tuple({{Relationship.Quantifiers.$i.MeasurementMethod}}, toFloat64OrNull({{Relationship.Quantifiers.$i.QuantifierAmount}}), {{Relationship.Quantifiers.$i.QuantifierUnits}})")
    done
    local IFS=,
    cat <<SQL
SELECT
    {{Relationship.StartNode.NodeID}} AS start_lei,
    {{Relationship.StartNode.NodeIDType}} AS start_node_type,
    {{Relationship.EndNode.NodeID}} AS end_lei,
    {{Relationship.EndNode.NodeIDType}} AS end_node_type,
    {{Relationship.RelationshipType}} AS relationship_type,
    {{Relationship.RelationshipStatus}} AS relationship_status,
    arrayFilter(x -> x.1 != '', [${periods[*]}]) AS periods,
    arrayFilter(x -> x.1 != '', [${quals[*]}]) AS qualifiers,
    arrayFilter(x -> x.1 != '', [${quants[*]}]) AS quantifiers,
    $(gleif_ts Registration.InitialRegistrationDate) AS initial_registration_date,
    $(gleif_ts Registration.LastUpdateDate) AS last_update_date,
    {{Registration.RegistrationStatus}} AS registration_status,
    $(gleif_ts Registration.NextRenewalDate) AS next_renewal_date,
    {{Registration.ManagingLOU}} AS managing_lou,
    {{Registration.ValidationSources}} AS validation_sources,
    {{Registration.ValidationDocuments}} AS validation_documents,
    {{Registration.ValidationReference}} AS validation_reference,
    toDateTime('__PUBLISH__', 'UTC') AS publish_date
FROM file('__ZIP__ :: *.csv', CSV, {{STRUCTURE}})
SETTINGS input_format_csv_skip_first_lines = 1
SQL
}

gleif_reporting_exceptions_template() {
    cat <<'SQL'
SELECT
    {{LEI}} AS lei,
    {{Exception.Category}} AS category,
    arrayFilter(x -> x != '', [{{Exception.Reason.1}}, {{Exception.Reason.2}}, {{Exception.Reason.3}}, {{Exception.Reason.4}}, {{Exception.Reason.5}}]) AS reasons,
    arrayFilter(x -> x != '', [{{Exception.Reference.1}}, {{Exception.Reference.2}}, {{Exception.Reference.3}}, {{Exception.Reference.4}}, {{Exception.Reference.5}}]) AS references,
    toDateTime('__PUBLISH__', 'UTC') AS publish_date
FROM file('__ZIP__ :: *.csv', CSV, {{STRUCTURE}})
SETTINGS input_format_csv_skip_first_lines = 1
SQL
}

# gleif_mapping_template <scheme> - every mapping file is "LEI,<identifier>"; the second
# column's name differs per file, so it is resolved by position 2 after checking the first.
gleif_mapping_template() {
    cat <<SQL
SELECT
    '$1' AS scheme,
    c2 AS identifier,
    {{LEI}} AS lei,
    '__FILE__' AS file_name,
    toDateTime('__PUBLISH__', 'UTC') AS published
FROM file('__ZIP__ :: *.csv', CSV, {{STRUCTURE}})
WHERE c2 != ''
SETTINGS input_format_csv_skip_first_lines = 1
SQL
}

# gleif_sql <template function> <zip> <publish date> [<args>] - the runnable SELECT
gleif_sql() {
    local fn="$1" zip="$2" pub="$3" sql; shift 3
    sql="$("$fn" "$@" | gleif_resolve "$zip")" || return 1
    sql="${sql//__ZIP__/$zip}"
    printf '%s\n' "${sql//__PUBLISH__/$pub}"
}

# gleif_ledger_last <kind> -> the source version the newest build of that kind was made from
gleif_ledger_last() {
    ch_query "SELECT argMax(source_version, loaded_at) FROM \`$DB\`.gleif_files WHERE kind = '$1'"
}

# gleif_build <table> <staging> <sql> <expected rows or empty> -> rows, after the swap
gleif_build() {
    local table="$1" staging="$2" sql="$3" expected="$4" qid rows staged
    qid="gleif-$table-$(date -u +%Y%m%d%H%M%S)"
    staging="$(create_staging "$table" "$staging")"
    INSERT_QUERY_ID="$qid" ch_insert_local "$staging" "$sql" \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staging\`"; die "$table: the insert failed"; }
    staged="$(inserted_rows "$qid")"
    rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$staging\`")"
    [ "$rows" = "$staged" ] || die "$table: staged $rows rows but the insert reports $staged"
    if [ -n "$expected" ] && [ "$rows" != "$expected" ]; then
        die "$table: staged $rows rows, the publish says $expected; not swapping"
    fi
    replace_from_staging "$table" "$staging"
    echo "$rows"
}

# gleif_ledger_write <kind> <table> <source version> <file> <url> <stated> <rows>
gleif_ledger_write() {
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$(basename "$4")" "$5" \
        "$(stat -c %s "$4")" "${6:-0}" "$7" "$(date -u '+%F %T')" \
    | ch --query "INSERT INTO \`$DB\`.gleif_files
                  (kind, table, source_version, file_name, url, bytes, stated_rows, rows, loaded_at)
                  FORMAT TabSeparated"
}

# gleif_run [force] - rebuild whatever the source has republished since the last build
gleif_run() {
    local force="${1:-0}" src pub kind publish count size url zip table sql rows last
    src="$WORK_DIR/src"
    mkdir -p "$src"

    pub="$WORK_DIR/publish.tsv"
    gleif_publish > "$pub.tmp" || die "could not read the golden copy publishes API"
    mv "$pub.tmp" "$pub"
    [ "$(wc -l < "$pub")" = 3 ] || die "the publishes API did not list lei2, rr and repex"

    while IFS=$'\t' read -r kind publish count size url; do
        case "$kind" in
            lei2)  table=gleif_lei ;;
            rr)    table=gleif_relationships ;;
            repex) table=gleif_reporting_exceptions ;;
        esac
        last="$(gleif_ledger_last "$kind")"
        if [ "$force" != 1 ] && [ "$last" = "$publish" ]; then
            log "$kind: the $publish golden copy is already loaded"
            continue
        fi
        # A golden copy holds every LEI ever issued; it has only ever grown.
        [ "$count" -gt "${GLEIF_MIN_LEIS:-3000000}" ] || [ "$kind" != lei2 ] \
            || die "lei2: the API states only $count records"
        zip="$src/$kind-$(tr -dc 0-9 <<<"$publish").csv.zip"
        log "$kind: fetching the $publish golden copy ($(numfmt --to=iec "$size"), $count records)"
        gleif_download "$url" "$zip" "$size" || die "$kind: download failed"
        find "$src" -name "$kind-*.csv.zip" ! -name "$(basename "$zip")" -delete
        sql="$(gleif_sql "gleif_${table#gleif_}_template" "$zip" "$publish")" \
            || die "$kind: the file's header is not the one this loader reads"
        rows="$(gleif_build "$table" "${table}_staging" "$sql" "$count")"
        gleif_ledger_write "$kind" "$table" "$publish" "$zip" "$url" "$count" "$rows"
        log "$kind: $(printf "%'d" "$rows") rows in $table"
    done < "$pub"

    gleif_run_mappings "$force"
}

# gleif_run_mappings [force] - the four mapping files, rebuilt together when any of them changed
gleif_run_mappings() {
    local force="${1:-0}" src="$WORK_DIR/src" m api scheme id name uploaded url zip changed=0 \
          meta="$WORK_DIR/mappings.tsv" staging qid rows staged sqls=()
    : > "$meta"
    for m in $GLEIF_MAPPINGS; do
        api="${m%%:*}"; scheme="${m#*:}"
        IFS=$'\t' read -r id name uploaded url < <(gleif_mapping_latest "$api") \
            || die "$api: could not read the mapping API"
        [ -n "$url" ] || die "$api: the mapping API returned no file"
        zip="$src/$api-$id.zip"
        [ "$(gleif_ledger_last "$api")" = "$id" ] || changed=1
        gleif_download "$url" "$zip" || die "$api: download failed"
        find "$src" -name "$api-*.zip" ! -name "$(basename "$zip")" -delete
        printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$api" "$scheme" "$id" "$name" "$uploaded" "$url" >> "$meta"
    done
    if [ "$changed" = 0 ] && [ "$force" != 1 ]; then
        log "mappings: no new mapping file"
        return 0
    fi

    staging="$(create_staging gleif_lei_mappings)"
    while IFS=$'\t' read -r api scheme id name uploaded url; do
        zip="$src/$api-$id.zip"
        sql="$(gleif_sql gleif_mapping_template "$zip" "$uploaded" "$scheme")" \
            || die "$api: the file's header does not start with LEI"
        sql="${sql//__FILE__/$name}"
        qid="gleif-mapping-$api-$id"
        INSERT_QUERY_ID="$qid" ch_insert_local "$staging" "$sql" \
            || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staging\`"; die "$api: the insert failed"; }
        rows="$(inserted_rows "$qid")"
        staged="$(ch_query "SELECT count() FROM \`$DB\`.\`$staging\` WHERE scheme = '$scheme'")"
        [ "$rows" = "$staged" ] || die "$api: staged $staged rows but the insert reports $rows"
        [ "$rows" -gt 0 ] || die "$api: the mapping file is empty"
        printf '%s\n' "$rows" > "$WORK_DIR/$api.rows"
    done < "$meta"
    # ANNA's file is the big one: 9.5 M pairs on 2026-11-28. A file under five million is a broken export.
    [ "$(ch_query "SELECT count() FROM \`$DB\`.\`$staging\` WHERE scheme = 'ISIN'")" -ge "${GLEIF_MIN_ISIN:-5000000}" ] \
        || die "the ISIN mapping is far smaller than it has ever been; not swapping"
    replace_from_staging gleif_lei_mappings "$staging"
    while IFS=$'\t' read -r api scheme id name uploaded url; do
        gleif_ledger_write "$api" gleif_lei_mappings "$id" "$src/$api-$id.zip" "$url" "" "$(cat "$WORK_DIR/$api.rows")"
    done < "$meta"
    log "mappings: $(printf "%'d" "$(table_rows gleif_lei_mappings)") identifier pairs"
}
