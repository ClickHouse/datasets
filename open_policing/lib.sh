# Stanford Open Policing Project - standardised records of US police stops, 89 state patrols and
# city police departments, about 230 million stops.
#
# https://openpolicing.stanford.edu/data/ - Open Data Commons Attribution License (ODC-BY 1.0),
# stated on the data page ("The Stanford Open Policing Project data are made available under the
# Open Data Commons Attribution License") and as the licence of both Stanford Digital Repository
# items the files live in.
#
# The files are in two items of the Stanford Digital Repository (SDR):
#
#   yg821jf8611   2020-04-01 release, every location (89 csv.zip)
#   wb225bk3255   2023-01-26 update ("v5") of 12 of them
#
# Each item's file list, with sizes and MD5s, is the JSON at purl.stanford.edu/<druid>.json, and
# that is the catalogue here rather than the HTML page: the page no longer links Pittsburgh
# (pa_pittsburgh), which is still in the repository. For each location the newest item wins.
# The project stopped collecting in 2020 and the 2023 update was the last; the update script
# only checks whether either item has changed.
#
# One zip per location, one CSV inside, 40 GB uncompressed in all; tx_statewide alone is 27
# million stops. Each location is a unit: read straight out of the zip (file('x.zip :: y.csv')
# - nothing is unpacked), staged in a table of its own, checked against an independent count,
# and moved into open_policing_stops. The ledger is written after the move; a run that died in
# between finds the location's rows already in the table and records them instead of loading
# them twice (the location leads the sort key, so asking costs nothing).
#
# Columns vary by location: every file has a subset of the project's standardised columns
# (documented in the opp repository's data_readme.md) plus location-specific raw_* columns. The
# files are read positionally, with each file's header mapped to the standardised columns by
# name. A header column that is neither standardised nor raw_* stops the load - that is the
# check that a renamed column does not silently become an empty one. raw_* columns go into the
# `raw` map, keyed without the prefix.
#
# Values: R wrote these files, so a missing value is the string NA; booleans are TRUE/FALSE. NA
# becomes NULL in typed columns and '' in text ones. Every typed value is converted with a
# function that throws on anything unparseable - a CAST to Nullable would turn a malformed
# number into NULL in silence.

OP_UA="${OP_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
# Newest first: a location in an earlier item is taken from there.
OP_DRUIDS="${OP_DRUIDS:-wb225bk3255 yg821jf8611}"
# 89 on 2026-11-28; a catalogue that comes back short means the repository has changed.
OP_MIN_LOCATIONS="${OP_MIN_LOCATIONS:-89}"

# op_catalogue <dir> - writes <dir>/catalogue.tsv: location, druid, release date, url, bytes, md5.
op_catalogue() {
    local dir="$1" d
    mkdir -p "$dir/purl"
    for d in $OP_DRUIDS; do
        curl -fsS --retry 3 --retry-delay 10 --max-time 300 -A "$OP_UA" -o "$dir/purl/$d.json" \
            "https://purl.stanford.edu/$d.json" || die "could not read the repository record for $d"
    done
    python3 -I - "$dir/purl" $OP_DRUIDS > "$dir/catalogue.tmp" <<'PY' || die "could not parse the repository records"
import json, re, sys, os
seen = set()
for druid in sys.argv[2:]:
    rec = json.load(open(os.path.join(sys.argv[1], druid + '.json')))
    for c in rec['structural']['contains']:
        for f in c['structural']['contains']:
            m = re.fullmatch(druid + r'_([a-z]{2})_([a-z0-9_-]+)_(\d{4})_(\d{2})_(\d{2})\.csv\.zip', f['filename'])
            if not m:
                continue
            loc = m.group(1) + '_' + m.group(2)
            if loc in seen:
                continue
            seen.add(loc)
            md5 = [d['digest'] for d in f.get('hasMessageDigests', []) if d['type'] == 'md5']
            if len(md5) != 1:
                sys.exit('%s has no MD5' % f['filename'])
            print('\t'.join([loc, druid, '%s-%s-%s' % m.group(3, 4, 5),
                             'https://stacks.stanford.edu/file/druid:%s/%s' % (druid, f['filename']),
                             str(f['size']), md5[0]]))
PY
    local n
    n="$(grep -c . "$dir/catalogue.tmp" || true)"
    [ "$n" -ge "$OP_MIN_LOCATIONS" ] || die "only $n locations in the repository records; expected $OP_MIN_LOCATIONS"
    sort "$dir/catalogue.tmp" > "$dir/catalogue.tsv"
    rm -f "$dir/catalogue.tmp"
}

# op_fetch <url> <dest> <bytes> <md5> - a resumable download, verified by MD5. Anything but a
# complete, matching file stops the run: the repository refusing us must not turn into 89
# warnings and a partial table.
op_fetch() {
    local url="$1" dest="$2" bytes="$3" md5="$4" tries=0
    mkdir -p "$(dirname "$dest")"
    if [ -s "$dest" ] && [ "$(md5sum < "$dest" | cut -d' ' -f1)" = "$md5" ]; then return 0; fi
    rm -f "$dest"
    # The .part is resumed with -C - across tries; the MD5 at the end is what makes that safe.
    while [ "$(stat -c %s "$dest.part" 2>/dev/null || echo 0)" -lt "$bytes" ]; do
        tries=$((tries + 1))
        [ "$tries" -le 5 ] || die "$url: still incomplete after 5 attempts"
        curl -fsS -L -C - --retry 3 --retry-delay 30 --max-time 7200 -A "$OP_UA" -o "$dest.part" "$url" \
            || warn "$url: attempt $tries failed (curl exit $?)"
    done
    [ "$(md5sum < "$dest.part" | cut -d' ' -f1)" = "$md5" ] || { rm -f "$dest.part"; die "$url: MD5 does not match the repository's"; }
    mv "$dest.part" "$dest"
}

# op_inspect <zip> - "<member>\t<header, comma-joined>\t<data rows>". The rows are counted with
# Python's csv module, independently of ClickHouse. A zip that does not hold exactly one CSV, or
# a header with a column that is neither standardised nor raw_*, stops the load.
op_inspect() {
    python3 -I - "$1" <<'PY'
import csv, io, re, sys, zipfile
KNOWN = set('''raw_row_number date time location lat lng geocode_source county_name neighborhood beat
district subdistrict division subdivision police_grid_number precinct region reporting_area sector
subsector substation service_area zone subject_age subject_race subject_sex officer_id_hash
officer_age officer_race officer_sex officer_years_of_service officer_assignment department_id
department_name unit type disposition violation arrest_made citation_issued warning_issued outcome
contraband_found contraband_drugs contraband_weapons contraband_alcohol contraband_other
frisk_performed search_conducted search_person search_vehicle search_basis reason_for_arrest
reason_for_frisk reason_for_search reason_for_stop speed posted_speed charged_speed
use_of_force_description use_of_force_reason vehicle_color vehicle_make vehicle_model vehicle_type
vehicle_registration_state vehicle_year notes'''.split())
z = zipfile.ZipFile(sys.argv[1])
members = [n for n in z.namelist() if n.lower().endswith('.csv')]
if len(members) != 1 or len(z.namelist()) != 1:
    sys.exit('%s: expected exactly one CSV inside, found %s' % (sys.argv[1], z.namelist()))
csv.field_size_limit(1 << 30)
with z.open(members[0]) as f:
    r = csv.reader(io.TextIOWrapper(f, encoding='utf-8', newline=''))
    header = next(r)
    header[0] = header[0].lstrip('﻿')
    bad = [h for h in header if h not in KNOWN and not re.fullmatch(r'raw_[A-Za-z0-9_.]+', h)]
    if bad:
        sys.exit('%s: columns that are neither standardised nor raw_*: %s' % (sys.argv[1], bad))
    if len(set(header)) != len(header):
        sys.exit('%s: a column name repeats in the header' % sys.argv[1])
    n = 0
    for row in r:
        if len(row) != len(header):
            sys.exit('%s: row %d has %d fields, the header %d' % (sys.argv[1], n + 2, len(row), len(header)))
        n += 1
print('%s\t%s\t%d' % (members[0], ','.join(header), n))
PY
}

# op_select <zip> <member> <header> <location> <release> - the SELECT for one location's file.
op_select() {
    python3 -I - "$@" <<'PY'
import sys
path, member, header, loc, release = sys.argv[1:]
header = header.split(',')
# Every standardised column, in table order, with how it is converted. Text NA becomes ''.
COLS = [
    ('raw_row_number', 's'), ('date', 'date'), ('time', 's'), ('location', 's'), ('lat', 'f'), ('lng', 'f'),
    ('geocode_source', 's'), ('county_name', 's'), ('neighborhood', 's'), ('beat', 's'), ('district', 's'),
    ('subdistrict', 's'), ('division', 's'), ('subdivision', 's'), ('police_grid_number', 's'), ('precinct', 's'),
    ('region', 's'), ('reporting_area', 's'), ('sector', 's'), ('subsector', 's'), ('substation', 's'),
    ('service_area', 's'), ('zone', 's'), ('subject_age', 'UInt16'), ('subject_race', 's'), ('subject_sex', 's'),
    ('officer_id_hash', 's'), ('officer_age', 'UInt16'), ('officer_race', 's'), ('officer_sex', 's'),
    ('officer_years_of_service', 'Int16'), ('officer_assignment', 's'), ('department_id', 's'),
    ('department_name', 's'), ('unit', 's'), ('type', 's'), ('disposition', 's'), ('violation', 's'),
    ('arrest_made', 'b'), ('citation_issued', 'b'), ('warning_issued', 'b'), ('outcome', 's'),
    ('contraband_found', 'b'), ('contraband_drugs', 'b'), ('contraband_weapons', 'b'), ('contraband_alcohol', 'b'),
    ('contraband_other', 'b'), ('frisk_performed', 'b'), ('search_conducted', 'b'), ('search_person', 'b'),
    ('search_vehicle', 'b'), ('search_basis', 's'), ('reason_for_arrest', 's'), ('reason_for_frisk', 's'),
    ('reason_for_search', 's'), ('reason_for_stop', 's'), ('speed', 'UInt16'), ('posted_speed', 'UInt16'),
    ('charged_speed', 'UInt16'), ('use_of_force_description', 's'), ('use_of_force_reason', 's'),
    ('vehicle_color', 's'), ('vehicle_make', 's'), ('vehicle_model', 's'), ('vehicle_type', 's'),
    ('vehicle_registration_state', 's'), ('vehicle_year', 'UInt32'), ('notes', 's'),
]
NULLS = {'f': 'Nullable(Float64)', 'date': 'Nullable(Date32)', 'b': 'Nullable(Bool)',
         'UInt16': 'Nullable(UInt16)', 'Int16': 'Nullable(Int16)', 'UInt32': 'Nullable(UInt32)'}
pos = {h: i + 1 for i, h in enumerate(header)}
def q(s):
    return "'" + s.replace('\\', '\\\\').replace("'", "\\'") + "'"
state, city = loc.split('_', 1)
city = ' '.join(w.capitalize() for w in city.replace('_', ' ').split(' '))
city = '-'.join(w[:1].upper() + w[1:] for w in city.split('-'))
out = ['%s AS location_id' % q(loc), '%s AS state' % q(state.upper()), '%s AS city' % q(city),
       'toDate(%s) AS release' % q(release)]
for name, kind in COLS:
    if name not in pos:
        out.append(("''" if kind == 's' else 'CAST(NULL, %s)' % q(NULLS[kind])) + ' AS ' + name)
        continue
    c = 'c%d' % pos[name]
    if kind == 's':
        e = "if(%s = 'NA', '', %s)" % (c, c)
    elif kind == 'b':
        e = "if(%s = 'NA', NULL, CAST(%s, 'Bool'))" % (c, c)
    elif kind == 'f':
        e = "if(%s = 'NA', NULL, toFloat64(%s))" % (c, c)
    elif kind == 'date':
        e = "if(%s = 'NA', NULL, toDate32(%s))" % (c, c)
    else:
        e = "if(%s = 'NA', NULL, to%s(%s))" % (c, kind, c)
    out.append(e + ' AS ' + name)
raw = [(h[4:], 'c%d' % pos[h]) for h in header if h.startswith('raw_') and h != 'raw_row_number']
if raw:
    out.append('map(%s) AS raw' % ', '.join('%s, %s' % (q(k), c) for k, c in raw))
else:
    out.append("CAST(map(), 'Map(String, String)') AS raw")
struct = ', '.join('c%d String' % (i + 1) for i in range(len(header)))
print('SELECT\n    ' + ',\n    '.join(out))
print("FROM file(%s, CSV, %s)" % (q(path + ' :: ' + member), q(struct)))
print('SETTINGS input_format_csv_skip_first_lines = 1')
PY
}

# op_load_one <location> <druid> <release> <url> <bytes> <md5> - one location, start to finish.
op_load_one() {
    local loc="$1" druid="$2" release="$3" url="$4" bytes="$5" md5="$6"
    local zip="$STATE_DIR/src/$(basename "$url")" info member header rows have staging staged
    op_fetch "$url" "$zip" "$bytes" "$md5"
    info="$(op_inspect "$zip")" || die "$loc: $(basename "$zip") failed inspection"
    IFS=$'\t' read -r member header rows <<<"$info"

    # Rows already in the table with no ledger row are a move that finished in a run that died
    # before it could record it. If they are exactly this file, record them; anything else needs
    # a person, not a second copy.
    have="$(ch_query "SELECT count() FROM \`$DB\`.open_policing_stops WHERE location_id = '$loc'")"
    if [ "$have" != 0 ]; then
        [ "$have" = "$rows" ] || die "$loc: the table holds $have rows of it but the file has $rows, and the ledger has none; repair by hand"
        warn "$loc: already in the table ($have rows) but not in the ledger; recording it"
    else
        staging="$(create_staging open_policing_stops "op_stage_$loc")"
        # A wide table with a map column: modest blocks, one insert thread (writer memory is shared).
        # A local array, not a prefix assignment: bash passes an array prefix as one string.
        local -a CH_INSERT_ARGS=(--max_insert_threads 1 --min_insert_block_size_rows 2000000 --min_insert_block_size_bytes 536870912)
        ch_insert_local "$staging" "$(op_select "$zip" "$member" "$header" "$loc" "$release")"
        staged="$(ch_query "SELECT count() FROM \`$DB\`.\`$staging\`")"
        [ "$staged" = "$rows" ] || die "$loc: staged $staged rows but the file has $rows"
        append_from_staging open_policing_stops "$staging"
    fi
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$loc" "$druid" "$release" "$url" "$bytes" "$md5" \
        "[$(sed "s/[^,][^,]*/'&'/g" <<<"$header")]" "$rows" "$(date -u '+%F %T')" \
        | ch --query "INSERT INTO \`$DB\`.open_policing_files
                      (location_id, druid, release, url, bytes, md5, columns, source_rows, loaded_at) FORMAT TabSeparated"
    log "$loc: $rows stops loaded"
    [ "${OP_KEEP_ZIPS:-0}" = 1 ] || rm -f "$zip"
}

# op_run - loads every location the ledger does not have yet. OP_ONLY=<loc>[,<loc>] narrows it,
# for smoke tests only.
op_run() {
    local cat="$WORK_DIR/catalogue.tsv" loc druid release url bytes md5 done_file pending n=0
    op_catalogue "$WORK_DIR"
    done_file="$WORK_DIR/done.txt"
    ch_query "SELECT location_id, md5 FROM \`$DB\`.open_policing_files" > "$done_file"
    pending="$WORK_DIR/pending.tsv"
    # A location is done when the ledger has it at the catalogue's MD5. Not awk's NR == FNR idiom:
    # with an empty ledger that treats the catalogue as the ledger and finds nothing to do.
    awk -F'\t' -v d="$done_file" 'BEGIN { while ((getline l < d) > 0) { split(l, a, "\t"); have[a[1] "\t" a[2]] = 1 } }
                                  !(($1 "\t" $6) in have)' "$cat" > "$pending"
    if [ -n "${OP_ONLY:-}" ]; then
        warn "OP_ONLY=$OP_ONLY: loading only those locations"
        awk -F'\t' -v only=",$OP_ONLY," 'index(only, "," $1 ",") > 0' "$pending" > "$pending.only"
        mv "$pending.only" "$pending"
    fi
    # A location whose file changed upstream is in the ledger under its old MD5; its rows would
    # have to go before the new ones arrive, which is a decision, not something to do on a cron.
    while IFS=$'\t' read -r loc druid release url bytes md5; do
        if grep -q "^$loc"$'\t' "$done_file"; then
            die "$loc: the repository's file has changed since it was loaded; reload it by hand (drop its rows, then its ledger row)"
        fi
    done < "$pending"
    log "$(wc -l < "$cat") locations in the repository, $(wc -l < "$pending") to load"
    # On descriptor 3: clickhouse local reads standard input when it is not a terminal, and would
    # swallow the rest of the list.
    while IFS=$'\t' read -r -u 3 loc druid release url bytes md5; do
        op_load_one "$loc" "$druid" "$release" "$url" "$bytes" "$md5"
        n=$((n + 1))
    done 3< "$pending"
    log "loaded $n locations"
}
