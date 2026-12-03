# ICEWS and POLECAT - machine-coded political events (who did what to whom, where, when) from
# news, 1995 to 2024, as published on Harvard Dataverse.
#
#   ICEWS Coded Event Data   doi:10.7910/DVN/28075    1995-01-01 to 2023-04-10, 20.4 M events
#   POLECAT Weekly Data      doi:10.7910/DVN/AJGVIT   2018-01-01 to mid 2024, 2.2 M events
#
# Licenses differ, and both are quoted verbatim in icews/LICENSE-icews.txt:
#   - ICEWS carries no open license. Its Dataverse record's restrictions say the materials are
#     subject to copyright protection, may only be used and copied for research and educational
#     purposes, and may not be used or copied for any commercial purposes; (c) 2015 Lockheed
#     Martin Corporation and BBN-Raytheon, all rights reserved. It is redistributed here under
#     exactly those terms, as the collection does for non-commercial data.
#   - POLECAT is CC0 1.0.
# Neither has a guestbook or terms to accept: the Dataverse access API serves every file
# anonymously (it redirects to a signed S3 URL).
#
# Both datasets are frozen: ICEWS's last file is the week to 2023-04-09 (the programme moved to
# POLECAT), and POLECAT's Dataverse record has not changed since 2024-08-16. The update asks
# Dataverse once a month whether either record has a new version and rebuilds that table if so.
#
# The files are read where they are: a zip member through file('x.zip :: y.tab'), nothing
# unpacked. Each table is rebuilt whole through one staging table, one insert per file, and each
# file's staged rows must match what Python counted in that file before anything is swapped.
#
# ICEWS traps, each handled here:
#   - Five shapes of file. Yearly .tab.zip (1995-2013), bare .tab (2014-2016, 2018-2019; 2015 and
#     2016 are "ingested" by Dataverse and are fetched with ?format=original, which is the file
#     as uploaded - its MD5 matches the record), Events.2017.20201119.zip, yearly zips 2020-2022,
#     and fifteen weekly zips for 2023. 2017, 2020-2022 and the first 2023 file have CRLF line
#     ends and 2017 a UTF-8 BOM; the CR is stripped from the last field.
#   - A zip inside a zip. 20230212-icews-events.zip also contains "20230226-icews-events.tab
#     (2).zip", which holds yet another copy of the 20230212 zip. Only .tab members are read.
#   - 2017 writes NULL. Empty fields are the literal string NULL in that file only; it is read
#     as empty.
#   - CAMEO codes lost their leading zero in 2020-2022 and the first 2023 file: '10' for '010',
#     '211' for '0211'. They are restored by rule - a 2-digit code, or a 3-digit one starting 2-9
#     but not 20, gets its zero back (CAMEO's roots are 01-20, root 01 has no 4-digit codes and
#     020 none either, so the rule is unambiguous) - and checked: every restored code is one the
#     zero-padded years use.
#   - Event ids are not unique across files. The 2014 file, released in 2016, reuses 145,312 ids
#     of the 2007, 2009 and 2013 files for different events. Within a file they are unique - except
#     that 2021 and 2022 repeat 5,789 and 7,946 rows exactly, every field equal. Those exact
#     repeats are dropped (the ledger records how many); colliding ids across files are kept,
#     both being real events.

ICEWS_DATAVERSE="${ICEWS_DATAVERSE:-https://dataverse.harvard.edu}"
ICEWS_DOI="${ICEWS_DOI:-doi:10.7910/DVN/28075}"
POLECAT_DOI="${POLECAT_DOI:-doi:10.7910/DVN/AJGVIT}"
ICEWS_UA="${ICEWS_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"

ICEWS_HEADER=$'Event ID\tEvent Date\tSource Name\tSource Sectors\tSource Country\tEvent Text\tCAMEO Code\tIntensity\tTarget Name\tTarget Sectors\tTarget Country\tStory ID\tSentence Number\tPublisher\tCity\tDistrict\tProvince\tCountry\tLatitude\tLongitude'
POLECAT_HEADER=$'Event ID\tEvent Date\tEvent Type\tEvent Mode\tEvent Intensity\tQuad Code\tContexts\tActor Name\tActor Country\tActor COW\tPrimary Actor Sector\tActor Sectors\tActor Title\tActor Name Raw\tWikipedia Actor ID\tRecipient Name\tRecipient Country\tRecipient COW\tPrimary Recipient Sector\tRecipient Sectors\tRecipient Title\tRecipient Name Raw\tWikipedia Recipient ID\tPlacename\tCity\tDistrict\tProvince\tCountry\tLatitude\tLongitude\tGeoNames ID\tRaw Placename\tFeature Type\tSource\tPublication Date\tStory People\tStory Organizations\tStory Locations\tLanguage\tVersion'

# icews_record <doi> <dest.json> - the dataset's current version record. Stops the run on failure.
icews_record() {
    curl -fsS --retry 3 --retry-delay 10 --max-time 300 -A "$ICEWS_UA" -o "$2.tmp" \
        "$ICEWS_DATAVERSE/api/datasets/:persistentId/?persistentId=$1" || die "could not read the Dataverse record of $1"
    mv "$2.tmp" "$2"
}

# icews_files <record.json> <table> - "<version>\t<file id>\t<name>\t<bytes>\t<md5>\t<url>" for every
# data file of the record: the event files, not the PDFs and the change log.
icews_files() {
    python3 -I - "$1" "$2" "$ICEWS_DATAVERSE" <<'PY'
import json, re, sys
rec, table, base = sys.argv[1:]
d = json.load(open(rec))
if d.get('status') != 'OK':
    sys.exit('the record is not OK: %s' % str(d)[:200])
v = d['data']['latestVersion']
if v.get('versionState') != 'RELEASED':
    sys.exit('the latest version is %s, not RELEASED' % v.get('versionState'))
ver = '%s.%s' % (v['versionNumber'], v['versionMinorNumber'])
pat = {'icews_events': r'(?i)(events\.\d{4}\.\d+\.tab(\.zip)?|events\.\d{4}\.\d+\.zip|\d{8}-icews-events(\.tab)?\.zip)',
       'polecat_events': r'ngecEvents\.DV\.\d{4}\.txt'}[table]
n = 0
for f in v['files']:
    df = f['dataFile']
    if not re.fullmatch(pat, df['filename']):
        continue
    if f.get('restricted'):
        sys.exit('%s is restricted' % df['filename'])
    if df.get('checksum', {}).get('type') != 'MD5':
        sys.exit('%s has no MD5' % df['filename'])
    # An ingested tabular file is served as Dataverse's re-export unless the original is asked for.
    url = '%s/api/access/datafile/%d%s' % (base, df['id'], '?format=original' if df.get('tabularData') else '')
    size = df.get('originalFileSize') or df['filesize']
    print('\t'.join([ver, str(df['id']), df['filename'], str(size), df['checksum']['value'], url]))
    n += 1
if n == 0:
    sys.exit('no data files in the record')
PY
}

# icews_fetch <url> <dest> <md5> - downloads and verifies; anything else stops the run.
icews_fetch() {
    local url="$1" dest="$2" md5="$3"
    if [ -s "$dest" ] && [ "$(md5sum < "$dest" | cut -d' ' -f1)" = "$md5" ]; then return 0; fi
    mkdir -p "$(dirname "$dest")"
    curl -fsS -L --retry 3 --retry-delay 30 --max-time 3600 -A "$ICEWS_UA" -o "$dest.part" "$url" \
        || die "$url: download failed; Dataverse may be refusing us, so stopping here"
    [ "$(md5sum < "$dest.part" | cut -d' ' -f1)" = "$md5" ] || { rm -f "$dest.part"; die "$url: MD5 does not match the record's"; }
    mv "$dest.part" "$dest"
}

# icews_members <file> - the readable path(s) of the event data in a downloaded file: the file
# itself, or "<zip> :: <member>" for each .tab inside a zip. Other members are reported and skipped.
icews_members() {
    case "$1" in
        *.zip)
            python3 -I - "$1" <<'PY'
import sys, zipfile
z = zipfile.ZipFile(sys.argv[1])
tabs = [n for n in z.namelist() if n.endswith('.tab')]
other = [n for n in z.namelist() if not n.endswith('.tab')]
if other:
    print('skipping %s inside %s' % (other, sys.argv[1]), file=sys.stderr)
if len(tabs) != 1:
    sys.exit('%s: expected one .tab inside, found %s' % (sys.argv[1], tabs))
print('%s :: %s' % (sys.argv[1], tabs[0]))
PY
            ;;
        *) echo "$1" ;;
    esac
}

# icews_inspect <path> <expected header> - "<crlf 0|1>\t<data rows>\t<distinct rows>", counted
# by Python, independently of the load. Dies unless the header is the expected one.
icews_inspect() {
    python3 -I - "$1" "$2" <<'PY'
import hashlib, sys, zipfile
path, want = sys.argv[1], sys.argv[2]
if ' :: ' in path:
    z, m = path.split(' :: ')
    f = zipfile.ZipFile(z).open(m)
else:
    f = open(path, 'rb')
header = f.readline()
crlf = header.endswith(b'\r\n')
h = header.decode('utf-8-sig').rstrip('\r\n')
if h != want:
    sys.exit('%s: unexpected header: %r' % (path, h[:300]))
rows, seen = 0, set()
for line in f:
    line = line.rstrip(b'\r\n')
    if not line:
        continue
    rows += 1
    seen.add(hashlib.blake2b(line, digest_size=16).digest())
print('%d\t%d\t%d' % (crlf, rows, len(seen)))
PY
}

# NULL in 2017's file, None in POLECAT's: both mean empty.
icews_s() { printf "if(%s IN ('', 'NULL'), '', %s)" "$1" "$1"; }

# icews_select <path> <crlf> <name> - one ICEWS file, exact repeats dropped.
icews_select() {
    local p="$1" crlf="$2" name="$3" last="c20"
    [ "$crlf" = 0 ] || last="trimRight(c20, '\\r')"
    cat <<SQL
SELECT DISTINCT
    toUInt64(c1) AS event_id,
    toDate(c2) AS event_date,
    $(icews_s c3) AS source_name,
    arrayFilter(x -> x != '', splitByChar(',', $(icews_s c4))) AS source_sectors,
    $(icews_s c5) AS source_country,
    $(icews_s c6) AS event_text,
    multiIf(length(c7) = 2, concat('0', c7),
            length(c7) = 3 AND substring(c7, 1, 1) BETWEEN '2' AND '9' AND NOT startsWith(c7, '20'), concat('0', c7),
            c7) AS cameo_code,
    toFloat32(c8) AS intensity,
    $(icews_s c9) AS target_name,
    arrayFilter(x -> x != '', splitByChar(',', $(icews_s c10))) AS target_sectors,
    $(icews_s c11) AS target_country,
    toUInt64(c12) AS story_id,
    toUInt16(c13) AS sentence_number,
    $(icews_s c14) AS publisher,
    $(icews_s c15) AS city,
    $(icews_s c16) AS district,
    $(icews_s c17) AS province,
    $(icews_s c18) AS country,
    if(c19 IN ('', 'NULL'), NULL, toFloat64(c19)) AS latitude,
    if($last IN ('', 'NULL'), NULL, toFloat64($last)) AS longitude,
    '$name' AS source_file
FROM file('$p', TSVRaw, '$(icews_struct 20)')
SETTINGS input_format_tsv_skip_first_lines = 1, input_format_tsv_crlf_end_of_line = $crlf
SQL
}

icews_struct() { local i out=""; for ((i = 1; i <= $1; i++)); do out+="${out:+, }c$i String"; done; echo "$out"; }

# polecat_select <path> <crlf> <name> - one POLECAT file, exact repeats dropped.
polecat_select() {
    local p="$1" crlf="$2" name="$3" i
    local -a n=(event_id event_date event_type event_mode event_intensity quad_code contexts
        actor_name actor_country actor_cow primary_actor_sector actor_sectors actor_title actor_name_raw
        wikipedia_actor_id recipient_name recipient_country recipient_cow primary_recipient_sector
        recipient_sectors recipient_title recipient_name_raw wikipedia_recipient_id placename city
        district province country latitude longitude geonames_id raw_placename feature_type source
        publication_date story_people story_organizations story_locations language version)
    local cols=""
    for ((i = 0; i < 40; i++)); do
        local c="c$((i + 1))" e
        [ "$crlf" = 0 ] || [ "$i" != 39 ] || c="trimRight(c40, '\\r')"
        case "${n[i]}" in
            event_date|publication_date) e="toDate($c)" ;;
            event_intensity) e="toFloat32($c)" ;;
            latitude|longitude) e="if($c = 'None', NULL, toFloat64($c))" ;;
            geonames_id) e="if($c = 'None', NULL, toUInt64($c))" ;;
            # Story lists end in a space before the field separator; trimmed.
            story_people|story_organizations|story_locations|contexts) e="if($c = 'None', '', trimBoth($c))" ;;
            *) e="if($c = 'None', '', $c)" ;;
        esac
        cols+="${cols:+,
}    $e AS ${n[i]}"
    done
    cat <<SQL
SELECT DISTINCT
$cols,
    '$name' AS source_file
FROM file('$p', TSVRaw, '$(icews_struct 40)')
SETTINGS input_format_tsv_skip_first_lines = 1, input_format_tsv_crlf_end_of_line = $crlf
SQL
}

# icews_build <table> <doi> [force] - rebuilds one table if its Dataverse version changed.
icews_build() {
    local t="$1" doi="$2" force="${3:-0}" rec="$WORK_DIR/$1.json" list="$WORK_DIR/$1.files.tsv"
    local src="$STATE_DIR/src/$1" ver have ver_ fid name bytes md5 url f p info crlf rows distinct
    local staging staged loaded=0 now header select
    icews_record "$doi" "$rec"
    icews_files "$rec" "$t" > "$list" || die "$t: could not list the record's files"
    # 43 ICEWS event files and 7 POLECAT ones on 2026-11-28; a record that lists fewer has changed
    # in a way to look at before replacing a table with it.
    local min=43
    [ "$t" = icews_events ] || min=7
    [ "$(grep -c . "$list")" -ge "$min" ] || die "$t: the record lists $(grep -c . "$list") data files, expected at least $min"
    ver="$(cut -f1 "$list" | sort -u)"
    [ "$(grep -c . <<<"$ver")" = 1 ] || die "$t: files of more than one version in the record"
    have="$(ch_query "SELECT argMax(version, loaded_at) FROM \`$DB\`.icews_files WHERE table_name = '$t'")"
    if [ "$force" != 1 ] && [ "$ver" = "$have" ]; then
        log "$t: Dataverse version $ver is the one loaded; nothing to do"
        return 0
    fi
    case "$t" in
        icews_events) header="$ICEWS_HEADER"; select=icews_select ;;
        polecat_events) header="$POLECAT_HEADER"; select=polecat_select ;;
    esac
    log "$t: building from Dataverse version $ver ($(wc -l < "$list") files)"
    # One insert thread: the writer's memory is shared with every other load. (An array cannot be
    # a prefix assignment of a function call - bash would pass it as one string.)
    local -a CH_INSERT_ARGS=(--max_insert_threads 1)
    staging="$(create_staging "$t")"
    now="$(date -u '+%F %T')"
    : > "$WORK_DIR/$t.ledger.tsv"
    while IFS=$'\t' read -r -u 3 ver_ fid name bytes md5 url; do
        f="$src/$name"
        icews_fetch "$url" "$f" "$md5"
        # Descriptors 3 and 4: clickhouse local reads standard input when it is not a terminal.
        while IFS= read -r -u 4 p; do
            info="$(icews_inspect "$p" "$header")" || die "$t: $p failed inspection"
            IFS=$'\t' read -r crlf rows distinct <<<"$info"
            ch_insert_local "$staging" "$("$select" "$p" "$crlf" "$name")"
            staged="$(ch_query "SELECT count() FROM \`$DB\`.\`$staging\` WHERE source_file = '$name'")"
            [ "$staged" = "$distinct" ] || die "$t: $name: staged $staged rows, but the file has $distinct distinct rows ($rows in all)"
            [ "$rows" = "$distinct" ] || log "$t: $name repeats $((rows - distinct)) rows exactly; loaded once each"
            printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$t" "$ver_" "$fid" "$name" "${p#* :: }" "$bytes" "$md5" \
                "$rows" "$((rows - distinct))" "$now" >> "$WORK_DIR/$t.ledger.tsv"
            loaded=$((loaded + distinct))
        done 4< <(icews_members "$f")
    done 3< "$list"
    staged="$(ch_query "SELECT count() FROM \`$DB\`.\`$staging\`")"
    [ "$staged" = "$loaded" ] || die "$t: staged $staged rows in all, expected $loaded"
    replace_from_staging "$t" "$staging"
    ch --query "INSERT INTO \`$DB\`.icews_files (table_name, version, file_id, file_name, member, bytes, md5,
                source_rows, duplicate_rows, loaded_at) FORMAT TabSeparated" < "$WORK_DIR/$t.ledger.tsv"
    log "$t: $loaded events from Dataverse version $ver"
}
