# f1db: the whole history of Formula One world-championship racing, rebuilt from scratch on every
# release and published as a zip of 47 CSVs.
#
# https://github.com/f1db/f1db - CC BY 4.0
#
# 4.5 MB compressed, 26 MB of CSV, and nine of those files are loaded here: the races, the three
# kinds of session result worth having, the pit stops, and the four entity tables they point at.
# The rest is reference data that only matters if you are rebuilding f1db itself - continents,
# chassis, engine part numbers, family relationships between drivers.
#
# The release is a snapshot, not an increment. f1db restates everything each time - a corrected
# 1952 grid arrives in the same file as last Sunday's race - so every table is replaced whole on
# every run and there is no ledger to keep.
#
# The column names are camelCase in the CSV and snake_case in the tables, and the mapping is
# derived rather than written down: f1db_select reads the header and converts it. Writing nine
# column lists by hand would be nine places for a new upstream column to be silently dropped.

F1DB_RELEASE="${F1DB_RELEASE:-https://github.com/f1db/f1db/releases/latest/download/f1db-csv.zip}"

# Which CSV feeds which table. The rest of the zip is not loaded; see above.
f1db_tables() {
    cat <<'EOF'
f1db-races.csv                          f1db_races
f1db-races-race-results.csv             f1db_race_results
f1db-races-qualifying-results.csv       f1db_qualifying_results
f1db-races-pit-stops.csv                f1db_pit_stops
f1db-drivers.csv                        f1db_drivers
f1db-constructors.csv                   f1db_constructors
f1db-circuits.csv                       f1db_circuits
f1db-seasons-driver-standings.csv       f1db_driver_standings
f1db-seasons-constructor-standings.csv  f1db_constructor_standings
EOF
}

# f1db_select <csv path> <table> -> the SELECT that reads that CSV into that table's columns.
#
# Only the columns the table actually declares are selected, so a new column upstream is ignored
# rather than failing the load, and a column that disappears upstream fails it loudly - which is
# the way round that wants to be noisy.
f1db_select() {
    local csv="$1" table="$2" want
    want="$(ch_query "SELECT arrayStringConcat(groupArray(name), ',') FROM system.columns
                      WHERE database = '$DB' AND table = '$table'")"
    python3 - "$csv" "$want" <<'PY'
import csv, re, sys
header = next(csv.reader(open(sys.argv[1], encoding='utf-8')))
want = sys.argv[2].split(',')
snake = {re.sub(r'(?<!^)(?=[A-Z])', '_', h).lower().replace('__', '_'): h for h in header}
missing = [c for c in want if c not in snake]
if missing:
    sys.exit('columns not in the CSV: ' + ', '.join(missing))
cols = ',\n       '.join('`%s` AS %s' % (snake[c], c) for c in want)
print('SELECT %s\nFROM file(%r, CSVWithNames)' % (cols, sys.argv[1]))
PY
}

# f1db_load <unpacked dir>
f1db_load() {
    local dir="$1" csv table sel n
    while read -r csv table; do
        [ -n "$table" ] || continue
        [ -f "$dir/$csv" ] || die "$csv is not in the release"
        sel="$(f1db_select "$dir/$csv" "$table")" || die "$table: could not map the columns"
        # clickhouse-local, not the writer: file() on the server reads only its user_files
        # directory, and these CSVs are in the dataset's work directory.
        local stage; stage="$(create_staging "$table")"
        ch_insert_local "$stage" "$sel" || {
            ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`"; die "$table: the load failed"; }
        replace_from_staging "$table" "$stage"
        n="$(table_rows "$table")"
        [ "${n:-0}" -gt 0 ] || die "$table: loaded nothing"
        log "$table: $(printf "%'d" "$n") rows"
    done < <(f1db_tables)
}
